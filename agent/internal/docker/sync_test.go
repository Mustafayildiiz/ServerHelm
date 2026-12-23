package docker_test

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/api/types/events"
	"github.com/moby/moby/client"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/dockertest"
)

const token = "shagt_docker"

const (
	dockerProblem  = "docker is not reachable, retrying"
	backendProblem = "service list was not delivered, retrying"
	delivered      = "service list delivered"
)

// Pending timers of the task.
const (
	idle       = 1 // waiting for the next list or the next attempt
	collecting = 2 // an event arrived, the list follows within a second
)

// syncTest is a running task with everything needed to drive it.
type syncTest struct {
	t     *testing.T
	ctx   context.Context
	clock *clock.Fake
	logs  apitest.Output
	stop  context.CancelFunc
	done  chan error
}

func startSync(t *testing.T, engine docker.Engine, backendURL string) *syncTest {
	t.Helper()
	st := &syncTest{
		t:     t,
		ctx:   testContext(t),
		clock: clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
		done:  make(chan error, 1),
	}
	backend, err := api.New(strings.Replace(backendURL, "127.0.0.1", "localhost", 1), "test")
	if err != nil {
		t.Fatal(err)
	}
	ctx, stop := context.WithCancel(st.ctx)
	st.stop = stop
	task := docker.Sync(engine, st.clock, slog.New(slog.NewJSONHandler(&st.logs, nil)))
	go func() { st.done <- task(ctx, backend.Agent(token)) }()
	return st
}

func (st *syncTest) waitFor(timers int) {
	st.t.Helper()
	if err := st.clock.BlockUntil(st.ctx, timers); err != nil {
		st.t.Fatalf("the task did not reach %d pending timers: %v; logs:\n%s", timers, err, st.logs.String())
	}
}

func (st *syncTest) advance(timers int, d time.Duration) {
	st.t.Helper()
	st.waitFor(timers)
	st.clock.Advance(d)
}

func (st *syncTest) wantLogged(text string, n int) {
	st.t.Helper()
	if got := strings.Count(st.logs.String(), text); got != n {
		st.t.Errorf("%q logged %d times, want %d; logs:\n%s", text, got, n, st.logs.String())
	}
}

// finish stops the task and checks that it cleaned up.
func (st *syncTest) finish(engine *dockertest.Engine) {
	st.t.Helper()
	warnings := strings.Count(st.logs.String(), `"level":"WARN"`)
	st.stop()
	if err := <-st.done; err != context.Canceled { //nolint:errorlint // returned as it is
		st.t.Errorf("the task returned %v", err)
	}
	st.waitFor(0)
	st.wantLogged(`"level":"WARN"`, warnings)
	st.wantLogged(dockertest.SecretEnv, 0)
	if n := engine.Streams(); n != 0 {
		st.t.Errorf("%d event streams are still open", n)
	}
}

// state returns the status of the only service in a list, or "none".
func state(t *testing.T, services []any) any {
	t.Helper()
	switch len(services) {
	case 0:
		return "none"
	case 1:
		return services[0].(map[string]any)["status"]
	default:
		t.Fatalf("services = %v", services)
		return nil
	}
}

func wantState(t *testing.T, backend *apitest.Backend, want string) {
	t.Helper()
	if got := state(t, backend.NextServices()); got != want {
		t.Errorf("reported state = %v, want %s", got, want)
	}
}

func wantNoList(t *testing.T, backend *apitest.Backend) {
	t.Helper()
	select {
	case r := <-backend.Services:
		t.Errorf("unexpected service list: %v", r.Body)
	default:
	}
}

func app(state container.ContainerState) dockertest.Container {
	return dockertest.Container{Name: "app", Labels: dockertest.Labels, State: state}
}

func newBackend(t *testing.T) *apitest.Backend {
	backend := apitest.New(t)
	backend.AddToken(token)
	return backend
}

func TestFullListAtStartAndEveryMinute(t *testing.T) {
	engine, backend := dockertest.New(t), newBackend(t)
	st := startSync(t, engine, backend.URL())
	wantState(t, backend, "none") // Docker answered, so an empty list is sent
	for range 3 {
		st.advance(idle, 59*time.Second)
		st.waitFor(idle)
		wantNoList(t, backend)
		engine.Set(app(container.StateRunning)) // without an event
		st.advance(idle, time.Second)
		wantState(t, backend, "running")
	}
	st.finish(engine)
	st.wantLogged(delivered, 1)
}

func TestListFollowsAnEventWithinThreeSeconds(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRunning)), newBackend(t)
	st := startSync(t, engine, backend.URL())
	wantState(t, backend, "running")
	st.waitFor(idle)

	stoppedAt := st.clock.Now()
	engine.Set(app(container.StateExited))
	engine.Emit(events.ActionDie)
	engine.Emit(events.ActionStop)
	st.advance(collecting, time.Second)
	wantState(t, backend, "stopped")
	if delay := st.clock.Now().Sub(stoppedAt); delay > 3*time.Second {
		t.Errorf("the list was sent after %s", delay)
	}
	st.waitFor(idle)
	wantNoList(t, backend) // both events led to one list

	engine.Remove("app")
	engine.Emit(events.ActionDestroy)
	st.advance(collecting, time.Second)
	wantState(t, backend, "none")
	st.finish(engine)
}

// A container that restarts all the time must not hold the list back.
func TestSteadyEventsDoNotDelayTheList(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRestarting)), newBackend(t)
	st := startSync(t, engine, backend.URL())
	wantState(t, backend, "restarting")
	for range 5 {
		st.waitFor(idle)
		engine.Emit(events.ActionStart)
		st.advance(collecting, 600*time.Millisecond)
		engine.Emit(events.ActionDie)
		wantNoList(t, backend)
		st.advance(collecting, 400*time.Millisecond)
		wantState(t, backend, "restarting")
	}
	st.finish(engine)
}

func TestChangeWhileAListIsBeingSent(t *testing.T) {
	received, release := make(chan string), make(chan struct{})
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		received <- string(body)
		<-release
		w.WriteHeader(http.StatusNoContent)
	}))
	defer server.Close()

	engine := dockertest.New(t, app(container.StateRunning))
	st := startSync(t, engine, server.URL)
	if body := <-received; !strings.Contains(body, `"running"`) {
		t.Errorf("first list: %s", body)
	}
	emitted := make(chan struct{})
	go func() {
		defer close(emitted)
		engine.Set(app(container.StateExited))
		engine.Emit(events.ActionDie)
	}()
	release <- struct{}{}
	<-emitted
	st.advance(collecting, time.Second)
	if body := <-received; !strings.Contains(body, `"stopped"`) {
		t.Errorf("second list: %s", body)
	}
	release <- struct{}{}
	st.waitFor(idle)
	st.finish(engine)
}

func TestDockerOutage(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRunning)), newBackend(t)
	st := startSync(t, engine, backend.URL())
	wantState(t, backend, "running")
	st.waitFor(idle)

	engine.Stop()
	st.logs.WaitFor(t, dockerProblem, 1)
	for range 10 {
		st.advance(idle, time.Minute)
	}
	st.waitFor(idle)
	wantNoList(t, backend)

	engine.Set(app(container.StateExited))
	engine.Start()
	st.advance(idle, time.Minute) // the longest possible delay between attempts
	wantState(t, backend, "stopped")
	st.waitFor(idle)

	// Events arrive again, and a single subscription is left.
	engine.Set(app(container.StateRunning))
	engine.Emit(events.ActionStart)
	st.advance(collecting, time.Second)
	wantState(t, backend, "running")
	if n := engine.Streams(); n != 1 {
		t.Errorf("%d event streams are open, want 1", n)
	}
	st.waitFor(idle)
	st.wantLogged(dockerProblem, 1)
	st.wantLogged(delivered, 2)

	// The next problem is retried quickly again.
	engine.EndStreams()
	st.logs.WaitFor(t, dockerProblem, 2)
	st.advance(idle, 2*time.Second)
	wantState(t, backend, "running")
	st.waitFor(idle)
	st.finish(engine)
}

func TestStartWithoutDocker(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRunning)), newBackend(t)
	engine.Stop()
	st := startSync(t, engine, backend.URL())
	for range 3 {
		st.advance(idle, time.Minute)
	}
	st.waitFor(idle)
	if n := backend.Requests(); n != 0 {
		t.Errorf("%d requests without Docker", n)
	}
	engine.Start()
	st.advance(idle, time.Minute)
	wantState(t, backend, "running")
	st.waitFor(idle)
	st.finish(engine)
}

// brokenEvents is a Docker whose event stream ends at once.
type brokenEvents struct{ *dockertest.Engine }

func (b brokenEvents) Events(ctx context.Context, options client.EventsListOptions) client.EventsResult {
	stream := b.Engine.Events(ctx, options)
	b.EndStreams()
	return stream
}

// Lists still go out, but at growing intervals instead of all the time.
func TestBrokenEventStream(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRunning)), newBackend(t)
	st := startSync(t, brokenEvents{engine}, backend.URL())
	started := st.clock.Now()
	for n := range 11 {
		for len(backend.Services) == 0 {
			st.advance(idle, time.Second)
			st.waitFor(idle)
		}
		wantState(t, backend, "running")
		st.logs.WaitFor(t, dockerProblem, n+1)
	}
	// The delays are at least 1, 2, 4, 8, 16, 30, 30, 30, 30 and 30 seconds.
	if passed := st.clock.Now().Sub(started); passed < 3*time.Minute {
		t.Errorf("11 lists within %s", passed)
	}
	st.waitFor(idle)
	st.finish(engine)
}

func TestListIsReadAgainAfterAFailedRequest(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRunning)), newBackend(t)
	backend.Stop()
	st := startSync(t, engine, backend.URL())
	for range 3 {
		st.advance(idle, time.Minute)
	}
	st.waitFor(idle)
	st.wantLogged(backendProblem, 1)
	st.wantLogged(dockerProblem, 0)
	if n := engine.Streams(); n != 0 {
		t.Errorf("%d event streams are open between the attempts", n)
	}

	engine.Set(app(container.StateExited))
	backend.Start()
	st.advance(idle, time.Minute)
	wantState(t, backend, "stopped")
	st.waitFor(idle)
	st.finish(engine)
}

func TestRevokedTokenEndsTheTask(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRunning)), newBackend(t)
	st := startSync(t, engine, backend.URL())
	wantState(t, backend, "running")
	backend.RevokeAll()
	st.advance(idle, time.Minute)
	if err := <-st.done; !api.IsRevoked(err) {
		t.Errorf("the task returned %v", err)
	}
	st.waitFor(0)
	st.wantLogged(`"level":"WARN"`, 0)
}

func TestStopWhileCollecting(t *testing.T) {
	engine, backend := dockertest.New(t, app(container.StateRunning)), newBackend(t)
	st := startSync(t, engine, backend.URL())
	wantState(t, backend, "running")
	st.waitFor(idle)
	engine.Emit(events.ActionDie)
	st.waitFor(collecting)
	st.finish(engine)
	wantNoList(t, backend)
}
