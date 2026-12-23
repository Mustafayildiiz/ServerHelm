package command_test

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/moby/moby/api/types/container"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/command"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/dockertest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
)

const (
	token = "shagt_command"
	// secretOutput is in the output of the container "web". It must not appear
	// in the agent's log.
	secretOutput = "output-secret"
)

// ttl is how long a command is valid (docs/03-mimari.md).
const ttl = 5 * time.Minute

var web = dockertest.Container{
	Name: "web", Labels: dockertest.Labels, State: container.StateRunning,
	Logs: []dockertest.Output{{Text: secretOutput + "\n"}},
}

// fixture is a running task with everything needed to drive it.
type fixture struct {
	t       *testing.T
	ctx     context.Context
	backend *apitest.Backend
	docker  *dockertest.Engine
	clock   *clock.Fake
	server  *clock.Server
	logs    apitest.Output
	client  *api.Client
	task    session.Task
	stop    context.CancelCauseFunc
	done    chan error
}

// newFixture prepares a task whose local clock is wrong by skew.
func newFixture(t *testing.T, skew time.Duration, containers ...dockertest.Container) *fixture {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	t.Cleanup(cancel)
	f := &fixture{
		t:       t,
		ctx:     ctx,
		backend: apitest.New(t),
		docker:  dockertest.New(t, containers...),
		clock:   clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC).Add(skew)),
	}
	f.backend.AddToken(token)
	f.server = clock.NewServer(f.clock)
	client, err := api.New(f.backend.URL(), "test")
	if err != nil {
		t.Fatal(err)
	}
	f.client = client
	f.task = command.Run(f.docker, f.clock, f.server, slog.New(slog.NewJSONHandler(&f.logs, nil)))
	return f
}

// start runs the task and waits until it asks for commands.
func start(t *testing.T, containers ...dockertest.Container) *fixture {
	t.Helper()
	f := newFixture(t, 0, containers...)
	f.server.Sync(f.clock.Now(), f.clock.Now())
	f.startSession(token)
	f.backend.WaitUntilIdle()
	return f
}

func (f *fixture) startSession(token api.Secret) {
	ctx, stop := context.WithCancelCause(f.ctx)
	f.stop = stop
	f.done = make(chan error, 1)
	go func() { f.done <- f.task(ctx, f.client.Agent(token)) }()
}

func (f *fixture) command(id, action, ref string) apitest.Command {
	return apitest.Command{ID: id, Action: action, Ref: ref, ExpiresAt: f.server.Now().Add(ttl)}
}

// wantResult checks the next result, given as "id outcome" or
// "id outcome: message", and that it has no other fields.
func (f *fixture) wantResult(want string) {
	f.t.Helper()
	r := f.backend.NextResult()
	got := fmt.Sprintf("%s %v", r.ID, r.Body["outcome"])
	fields := 1
	if message, ok := r.Body["message"]; ok {
		got += fmt.Sprintf(": %v", message)
		fields++
	}
	if got != want || len(r.Body) != fields || r.Token != token {
		f.t.Errorf("result = %q (%v), want %q", got, r.Body, want)
	}
}

// wantCalls checks all calls to Docker so far.
func (f *fixture) wantCalls(want ...string) {
	f.t.Helper()
	if got := f.docker.Calls(); !slices.Equal(got, want) {
		f.t.Errorf("Docker calls = %q, want %q", got, want)
	}
}

func (f *fixture) wantLogged(text string, n int) {
	f.t.Helper()
	if got := strings.Count(f.logs.String(), text); got != n {
		f.t.Errorf("%q logged %d times, want %d; logs:\n%s", text, got, n, f.logs.String())
	}
}

// advance moves the clock when the task waits for the next attempt.
func (f *fixture) advance(d time.Duration) {
	f.t.Helper()
	if err := f.clock.BlockUntil(f.ctx, 1); err != nil {
		f.t.Fatalf("the task does not wait for another attempt: %v; logs:\n%s", err, f.logs.String())
	}
	f.clock.Advance(d)
}

// advanceUntilIdle moves the clock in steps for as long as the task waits for
// another attempt, and returns when it asks for commands again.
func (f *fixture) advanceUntilIdle() {
	f.t.Helper()
	ctx, cancel := context.WithCancel(f.ctx)
	defer cancel()
	idle := f.backend.Idle()
	go func() {
		defer cancel()
		select {
		case <-idle:
		case <-ctx.Done():
		}
	}()
	for f.clock.BlockUntil(ctx, 1) == nil {
		f.clock.Advance(time.Second)
	}
	f.backend.WaitUntilIdle()
}

// ended waits for the end of the task and checks that it cleaned up.
func (f *fixture) ended() error {
	f.t.Helper()
	var err error
	select {
	case err = <-f.done:
	case <-f.ctx.Done():
		f.t.Fatalf("the task did not end; logs:\n%s", f.logs.String())
	}
	if err := f.clock.BlockUntil(f.ctx, 0); err != nil {
		f.t.Errorf("timers are still pending: %v", err)
	}
	if n := len(f.backend.Results); n != 0 {
		f.t.Errorf("%d unexpected results", n)
	}
	for _, secret := range []string{token, dockertest.SecretEnv, secretOutput, "private"} {
		f.wantLogged(secret, 0)
	}
	return err
}

// finish stops a task that has nothing to do.
func (f *fixture) finish() {
	f.t.Helper()
	f.backend.WaitUntilIdle()
	f.stop(nil)
	if err := f.ended(); !errors.Is(err, context.Canceled) {
		f.t.Errorf("the task returned %v", err)
	}
}

func TestSuccessfulCommands(t *testing.T) {
	const running, exited = container.StateRunning, container.StateExited
	tests := []struct {
		action string
		before container.ContainerState
		call   string
	}{
		{"start", exited, "start web"},
		{"start", running, "start web"},
		{"stop", running, "stop web 10s"},
		{"stop", exited, "stop web 10s"},
		{"restart", running, "restart web 10s"},
		{"restart", exited, "restart web 10s"},
	}
	for _, tt := range tests {
		t.Run(tt.action+" when "+string(tt.before), func(t *testing.T) {
			c := web
			c.State = tt.before
			f := start(t, c)
			f.docker.OnCall(func(_ context.Context, call string) error {
				if state := f.backend.CommandState("1"); call == tt.call && state != "acked" {
					t.Errorf("executed in the state %s", state)
				}
				return nil
			})
			f.backend.Queue(f.command("1", tt.action, "web"))
			f.wantResult("1 succeeded")
			// Once before the acknowledgement and once right before the action.
			f.wantCalls("inspect web", "inspect web", tt.call)
			f.finish()
			f.wantLogged(`"msg":"executing command","command":"1","action":"`+tt.action+`","service":"web"`, 1)
		})
	}
}

func TestLogsTail(t *testing.T) {
	c := web
	c.Logs = []dockertest.Output{{Text: "one\n"}, {Stderr: true, Text: "tw\xffo\n"}, {Text: secretOutput + "\n"}}
	silent := dockertest.Container{Name: "silent", Labels: dockertest.Labels, State: container.StateExited, TTY: true}
	f := start(t, c, silent)
	tests := []struct {
		ref   string
		lines int
		call  string
		want  string
	}{
		{"web", 2, "logs web 2", "two\n" + secretOutput + "\n"},
		{"web", 0, "logs web 200", "one\ntwo\n" + secretOutput + "\n"},
		{"web", 9999, "logs web 500", "one\ntwo\n" + secretOutput + "\n"},
		{"silent", 10, "logs silent 10", ""},
	}
	for i, tt := range tests {
		cmd := f.command(fmt.Sprint(i), "logs_tail", tt.ref)
		cmd.Lines = tt.lines
		f.backend.Queue(cmd)
		r := f.backend.NextResult()
		if want := map[string]any{"outcome": "succeeded", "output": tt.want}; !reflect.DeepEqual(r.Body, want) {
			t.Errorf("result = %q, want %q", r.Body, want)
		}
		if calls := f.docker.Calls(); calls[len(calls)-1] != tt.call {
			t.Errorf("last call = %q, want %q", calls[len(calls)-1], tt.call)
		}
	}
	f.finish()
}

func TestRejectedCommands(t *testing.T) {
	const (
		notFound    = "Konteyner bulunamadı"
		notLabeled  = "Konteyner artık ServerHelm etiketi taşımıyor"
		forbidden   = "İzin verilmeyen eylem"
		expired     = "Komutun süresi geçmiş"
		unreachable = "Docker'a ulaşılamıyor"
	)
	type test struct {
		name, action, ref string
		age               time.Duration
		docker            func(*dockertest.Engine)
		message           string
		calls             []string
	}
	tests := []test{
		{name: "unlabeled", action: "stop", ref: "private", message: notLabeled, calls: []string{"inspect private"}},
		{name: "unlabeled logs", action: "logs_tail", ref: "private", message: notLabeled, calls: []string{"inspect private"}},
		{name: "label is false", action: "stop", ref: "disabled", message: notLabeled, calls: []string{"inspect disabled"}},
		{name: "missing", action: "start", ref: "gone", message: notFound, calls: []string{"inspect gone"}},
		{name: "ID of a container", action: "stop", ref: "id-of-web", message: notFound, calls: []string{"inspect web"}},
		{name: "beginning of an ID", action: "stop", ref: "id-of-w", message: notFound, calls: []string{"inspect web"}},
		{name: "path instead of a name", action: "stop", ref: "web/stop?x=", message: notFound},
		{name: "no name", action: "stop", message: notFound},
		{name: "expired", action: "stop", ref: "web", age: ttl, message: expired},
		{name: "long expired", action: "stop", ref: "web", age: 24 * time.Hour, message: expired},
		{name: "Docker is down", action: "start", ref: "web", docker: (*dockertest.Engine).Stop, message: unreachable, calls: []string{"inspect web"}},
		{name: "Docker does not answer", action: "start", ref: "web", docker: func(e *dockertest.Engine) {
			e.OnCall(func(context.Context, string) error { return context.DeadlineExceeded })
		}, message: unreachable, calls: []string{"inspect web"}},
		{name: "Docker error", action: "start", ref: "web", docker: func(e *dockertest.Engine) {
			e.OnCall(func(context.Context, string) error { return dockertest.Error("database is locked") })
		}, message: "database is locked", calls: []string{"inspect web"}},
	}
	for _, action := range []string{"", "exec", "remove", "kill", "create", "Stop", "stop ", "logs"} {
		tests = append(tests, test{name: fmt.Sprintf("action %q", action), action: action, ref: "web", message: forbidden})
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := start(t, web,
				dockertest.Container{Name: "private", State: container.StateRunning},
				dockertest.Container{Name: "disabled", Labels: map[string]string{"serverhelm.enable": "false"}, State: container.StateRunning},
			)
			if tt.docker != nil {
				tt.docker(f.docker)
			}
			c := f.command("1", tt.action, tt.ref)
			c.ExpiresAt = c.ExpiresAt.Add(-tt.age)
			f.backend.Queue(c)
			// The fake backend accepts "rejected" only without an acknowledgement.
			f.wantResult("1 rejected: " + tt.message)
			f.wantCalls(tt.calls...)
			f.finish()
			f.wantLogged("executing command", 0)
		})
	}
}

// The label is looked up before the acknowledgement, because the backend
// accepts "rejected" only until then. After an acknowledgement that failed
// there is not a single call to Docker.
func TestNothingIsExecutedWithoutAcknowledgement(t *testing.T) {
	answer := func(status int, code string) apitest.Fault {
		return func(w http.ResponseWriter, _ *http.Request, _ http.Handler) {
			apitest.WriteError(w, status, code, "Hata")
		}
	}
	tests := []struct {
		name  string
		fault apitest.Fault
		retry bool
	}{
		{"finished", answer(409, "command_finished"), false},
		{"not found", answer(404, "not_found"), false},
		{"unauthorized by a proxy", answer(401, ""), false},
		{"wrong success status", func(w http.ResponseWriter, _ *http.Request, _ http.Handler) {
			apitest.WriteJSON(w, 200, `{}`)
		}, false},
		{"redirect", func(w http.ResponseWriter, r *http.Request, _ http.Handler) {
			http.Redirect(w, r, "/healthz", http.StatusFound)
		}, false},
		{"internal error", answer(500, "internal"), true},
		{"proxy error", apitest.Unavailable, true},
		{"lost request", apitest.LostRequest, true},
		{"lost answer", apitest.LostAnswer, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := start(t, web)
			// More than there is time for.
			f.backend.Fail("/1/ack", slices.Repeat([]apitest.Fault{tt.fault}, 100)...)
			f.backend.Queue(f.command("1", "stop", "web"))
			began := f.clock.Now()
			f.advanceUntilIdle()
			want := time.Duration(0)
			if tt.retry {
				want = ttl - time.Second // the last attempt can still lead to an execution
			}
			if passed := f.clock.Now().Sub(began); passed != want {
				t.Errorf("given up after %s, want %s", passed, want)
			}
			f.wantCalls("inspect web")
			f.wantLogged("it was not acknowledged", 1)

			// The next command is not affected.
			f.backend.Queue(f.command("2", "stop", "web"))
			f.wantResult("2 succeeded")
			f.wantCalls("inspect web", "inspect web", "inspect web", "stop web 10s")
			f.finish()
			f.wantLogged("executing command", 1)
		})
	}
}

// The backend counts the command as being executed as soon as the first request
// arrives, and confirms it again when the agent repeats the request.
func TestAcknowledgementIsRepeated(t *testing.T) {
	f := start(t, web)
	f.backend.Fail("/ack", apitest.LostAnswer, apitest.Unavailable, apitest.LostRequest)
	f.backend.Queue(f.command("1", "restart", "web"))
	for range 3 {
		f.advance(time.Minute)
	}
	f.wantResult("1 succeeded")
	f.wantCalls("inspect web", "inspect web", "restart web 10s")
	f.finish()
}

// What was checked before the acknowledgement may have changed since.
func TestCheckedAgainAfterAcknowledgement(t *testing.T) {
	tests := []struct {
		name    string
		change  func(*fixture)
		message string
		calls   []string
	}{
		{"label removed", func(f *fixture) {
			f.docker.Set(dockertest.Container{Name: "web", State: container.StateRunning})
		}, "Konteyner artık ServerHelm etiketi taşımıyor", []string{"inspect web", "inspect web"}},
		{"container removed", func(f *fixture) { f.docker.Remove("web") }, "Konteyner bulunamadı", []string{"inspect web", "inspect web"}},
		{"Docker stopped", func(f *fixture) { f.docker.Stop() }, "Docker'a ulaşılamıyor", []string{"inspect web", "inspect web"}},
		{"expired", func(f *fixture) { f.clock.Advance(ttl) }, "Komutun süresi geçmiş", []string{"inspect web"}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := start(t, web)
			f.backend.Fail("/ack", func(w http.ResponseWriter, r *http.Request, next http.Handler) {
				tt.change(f)
				next.ServeHTTP(w, r)
			})
			f.backend.Queue(f.command("1", "stop", "web"))
			// Not "rejected": docs/03-mimari.md has no way from "acked" to it.
			f.wantResult("1 failed: " + tt.message)
			f.wantCalls(tt.calls...)
			f.finish()
			f.wantLogged("executing command", 0)
		})
	}
}

func TestFailedCommands(t *testing.T) {
	long := strings.Repeat("ş", 150) + "\x00\xff" + strings.Repeat("x", 150)
	tests := []struct {
		name string
		err  error
		want string
	}{
		{"message of Docker", dockertest.Error("port is already allocated"), "port is already allocated"},
		{"long message", dockertest.Error(long), strings.Repeat("ş", 150) + strings.Repeat("x", 50)},
		{"no answer in time", context.DeadlineExceeded, "Docker'a ulaşılamıyor"},
		{"connection is lost", errors.New("EOF at tcp://192.0.2.1:2375"), "Docker'a ulaşılamıyor"},
	}
	for _, action := range []string{"start", "stop", "restart", "logs_tail"} {
		for _, tt := range tests {
			t.Run(action+"/"+tt.name, func(t *testing.T) {
				f := start(t, web)
				f.docker.OnCall(func(ctx context.Context, call string) error {
					if strings.HasPrefix(call, "inspect") {
						return nil
					}
					if _, limited := ctx.Deadline(); !limited {
						t.Errorf("%q has no time limit", call)
					}
					return tt.err
				})
				f.backend.Queue(f.command("1", action, "web"))
				f.wantResult("1 failed: " + tt.want)
				f.finish()
			})
		}
	}
}

func TestExpiryFollowsTheClockOfTheBackend(t *testing.T) {
	serverNow := time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)
	for _, skew := range []time.Duration{0, 24 * time.Hour, -24 * time.Hour} {
		t.Run(skew.String(), func(t *testing.T) {
			f := newFixture(t, skew, web)
			f.backend.Queue(
				apitest.Command{ID: "valid", Action: "start", Ref: "web", ExpiresAt: serverNow.Add(time.Second)},
				apitest.Command{ID: "expired", Action: "stop", Ref: "web", ExpiresAt: serverNow},
			)
			f.startSession(token)
			f.server.Sync(f.clock.Now(), serverNow) // what the first heartbeat does
			f.wantResult("valid succeeded")
			f.wantResult("expired rejected: Komutun süresi geçmiş")
			f.finish()
		})
	}
}

// Before the first heartbeat a command could be judged by a wrong clock.
func TestNoCommandIsFetchedBeforeTheTimeIsKnown(t *testing.T) {
	f := newFixture(t, 0, web)
	f.startSession(token)
	f.stop(nil)
	if err := f.ended(); !errors.Is(err, context.Canceled) {
		t.Errorf("the task returned %v", err)
	}
	if n := f.backend.Requests(); n != 0 {
		t.Errorf("%d requests", n)
	}
}

func TestRepeatedCommandIsIgnored(t *testing.T) {
	f := start(t, web)
	first := f.command("1", "restart", "web")
	rejected := f.command("2", "bogus", "web")
	f.backend.Queue(first, first, rejected)
	f.wantResult("1 succeeded")
	f.wantResult("2 rejected: İzin verilmeyen eylem")
	f.backend.WaitUntilIdle()

	// In a later answer, with a new command next to it.
	f.backend.Queue(first, rejected, f.command("3", "stop", "web"))
	f.wantResult("3 succeeded")
	f.backend.WaitUntilIdle()

	// After pairing again the same task gets another token.
	f.stop(session.ErrTokenGone)
	if err := f.ended(); !errors.Is(err, context.Canceled) {
		t.Errorf("the task returned %v", err)
	}
	const second = "shagt_second"
	f.backend.WaitUntilGone()
	f.backend.AddToken(second)
	f.startSession(second)
	f.backend.Queue(first)
	f.logs.WaitFor(t, "delivered again", 4)
	f.advance(time.Second) // see TestImmediateAnswersAreNotRequestedAllTheTime
	f.finish()

	f.wantCalls("inspect web", "inspect web", "restart web 10s", "inspect web", "inspect web", "stop web 10s")
	f.wantLogged("executing command", 2)
}

func TestCommandsRunOneAfterAnother(t *testing.T) {
	f := start(t, web, dockertest.Container{Name: "db", Labels: dockertest.Labels, State: container.StateRunning})
	started, release := make(chan struct{}), make(chan struct{})
	f.docker.OnCall(func(_ context.Context, call string) error {
		if call == "stop web 10s" {
			close(started)
			<-release
		}
		return nil
	})
	f.backend.Queue(f.command("1", "stop", "web"), f.command("2", "stop", "db"), f.command("3", "start", "web"))
	<-started
	f.backend.Queue(f.command("4", "start", "db"))
	for id, want := range map[string]string{"1": "acked", "2": "sent", "3": "sent", "4": "queued"} {
		if got := f.backend.CommandState(id); got != want {
			t.Errorf("command %s is %s, want %s", id, got, want)
		}
	}
	close(release)
	for id := range 4 {
		f.wantResult(fmt.Sprintf("%d succeeded", id+1))
	}
	f.wantCalls(
		"inspect web", "inspect web", "stop web 10s",
		"inspect db", "inspect db", "stop db 10s",
		"inspect web", "inspect web", "start web",
		"inspect db", "inspect db", "start db",
	)
	f.finish()
}

func TestResultIsRepeated(t *testing.T) {
	f := start(t, web)
	f.backend.Fail("/result", apitest.Unavailable, apitest.LostRequest)
	f.backend.Queue(f.command("1", "stop", "web"))
	f.advance(2 * time.Second) // the longest first delay
	f.advance(4 * time.Second)
	f.wantResult("1 succeeded")
	f.wantCalls("inspect web", "inspect web", "stop web 10s")

	// The answer is lost, so the repetition is told that the command is finished.
	f.backend.WaitUntilIdle()
	f.backend.Fail("/result", apitest.LostAnswer)
	f.backend.Queue(f.command("2", "start", "web"))
	f.wantResult("2 succeeded")
	f.advance(2 * time.Second)
	f.finish()
	f.wantLogged("was not delivered", 0)
}

func TestResultIsDropped(t *testing.T) {
	t.Run("after two minutes", func(t *testing.T) {
		f := start(t, web)
		f.backend.Fail("/result", slices.Repeat([]apitest.Fault{apitest.Unavailable}, 100)...)
		f.backend.Queue(f.command("1", "stop", "web"))
		began := f.clock.Now()
		f.advanceUntilIdle()
		if passed := f.clock.Now().Sub(began); passed != 2*time.Minute {
			t.Errorf("given up after %s", passed)
		}
		f.wantLogged("was not delivered", 1)
		f.finish()
	})
	t.Run("when the backend did not wait", func(t *testing.T) {
		f := start(t, web)
		f.docker.OnCall(func(_ context.Context, call string) error {
			if strings.HasPrefix(call, "stop") {
				f.backend.TimeOut()
			}
			return nil
		})
		f.backend.Queue(f.command("1", "stop", "web"))
		f.finish()
		f.wantCalls("inspect web", "inspect web", "stop web 10s")
		if state := f.backend.CommandState("1"); state != "timeout" {
			t.Errorf("state = %s", state)
		}
	})
}

func TestPollOutage(t *testing.T) {
	f := start(t, web)
	f.backend.Stop()
	f.logs.WaitFor(t, "commands cannot be fetched", 1)
	for range 5 {
		f.advance(time.Minute)
	}
	if err := f.clock.BlockUntil(f.ctx, 1); err != nil {
		t.Fatal(err)
	}
	f.backend.Start()
	f.advance(time.Minute)
	f.backend.WaitUntilIdle()
	f.backend.Queue(f.command("1", "stop", "web"))
	f.wantResult("1 succeeded")
	f.finish()
	f.wantLogged("commands cannot be fetched", 1)
}

func TestImmediateAnswersAreNotRequestedAllTheTime(t *testing.T) {
	f := newFixture(t, 0, web)
	f.server.Sync(f.clock.Now(), f.clock.Now())
	const empty = 5
	f.backend.Fail("/poll", slices.Repeat([]apitest.Fault{func(w http.ResponseWriter, _ *http.Request, _ http.Handler) {
		apitest.WriteJSON(w, 200, `{"commands":[]}`)
	}}, empty)...)
	f.startSession(token)
	for i := range empty {
		if err := f.clock.BlockUntil(f.ctx, 1); err != nil {
			t.Fatal(err)
		}
		if n := f.backend.Requests(); n != i+1 {
			t.Errorf("%d requests within %d seconds", n, i)
		}
		f.clock.Advance(time.Second)
	}
	f.finish()
}

func TestRevokedTokenEndsTheTask(t *testing.T) {
	revoke := func(f *fixture) apitest.Fault {
		return func(w http.ResponseWriter, r *http.Request, next http.Handler) {
			f.backend.RevokeAll()
			next.ServeHTTP(w, r)
		}
	}
	tests := []struct {
		request string
		calls   []string
	}{
		{"/poll", nil},
		{"/ack", []string{"inspect web"}},
		{"/result", []string{"inspect web", "inspect web", "stop web 10s"}},
	}
	for _, tt := range tests {
		t.Run(tt.request, func(t *testing.T) {
			f := newFixture(t, 0, web)
			f.server.Sync(f.clock.Now(), f.clock.Now())
			f.backend.Queue(f.command("1", "stop", "web"), f.command("2", "start", "web"))
			f.backend.Fail(tt.request, revoke(f))
			f.startSession(token)
			if err := f.ended(); !api.IsRevoked(err) {
				t.Errorf("the task returned %v", err)
			}
			f.wantCalls(tt.calls...)
		})
	}
}

// Neither stopping the agent nor revoking its token may interrupt a restart
// between "stop" and "start". Only the result differs.
func TestSessionEndsDuringAnOperation(t *testing.T) {
	tests := []struct {
		name  string
		cause error
		state string
	}{
		{"agent is stopped", nil, "succeeded"},
		{"token is gone", session.ErrTokenGone, "acked"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			c := web
			c.State = container.StateExited
			f := start(t, c)
			f.docker.OnCall(func(ctx context.Context, call string) error {
				if strings.HasPrefix(call, "restart") {
					f.stop(tt.cause)
				}
				return ctx.Err()
			})
			f.backend.Queue(f.command("1", "restart", "web"), f.command("2", "stop", "web"))
			if tt.state == "succeeded" {
				f.wantResult("1 succeeded")
			}
			if err := f.ended(); !errors.Is(err, context.Canceled) {
				t.Errorf("the task returned %v", err)
			}
			f.wantCalls("inspect web", "inspect web", "restart web 10s")
			for id, want := range map[string]string{"1": tt.state, "2": "sent"} {
				if got := f.backend.CommandState(id); got != want {
					t.Errorf("command %s is %s, want %s", id, got, want)
				}
			}
		})
	}
}

// A command whose execution has not begun is left alone. The backend ends it.
func TestSessionEndsBeforeTheOperation(t *testing.T) {
	during := map[string]func(*fixture, func()){
		"acknowledgement": func(f *fixture, stop func()) {
			f.backend.Fail("/ack", func(w http.ResponseWriter, r *http.Request, next http.Handler) {
				next.ServeHTTP(w, r)
				stop()
			})
		},
		"second check": func(f *fixture, stop func()) {
			f.docker.OnCall(func(ctx context.Context, _ string) error {
				if len(f.docker.Calls()) == 2 {
					stop()
				}
				return ctx.Err()
			})
		},
	}
	for name, prepare := range during {
		for _, cause := range []error{nil, session.ErrTokenGone} {
			t.Run(fmt.Sprintf("%s/%v", name, cause), func(t *testing.T) {
				f := start(t, web)
				prepare(f, func() { f.stop(cause) })
				f.backend.Queue(f.command("1", "stop", "web"))
				if err := f.ended(); !errors.Is(err, context.Canceled) {
					t.Errorf("the task returned %v", err)
				}
				for _, call := range f.docker.Calls() {
					if call != "inspect web" {
						t.Errorf("call %q after the session has ended", call)
					}
				}
				if state := f.backend.CommandState("1"); state != "acked" {
					t.Errorf("state = %s", state)
				}
				f.wantLogged("command finished", 0)
			})
		}
	}
}

func TestStopWhileTheResultIsRepeated(t *testing.T) {
	f := start(t, web)
	f.backend.Fail("/result", apitest.Unavailable)
	f.backend.Queue(f.command("1", "stop", "web"))
	if err := f.clock.BlockUntil(f.ctx, 1); err != nil {
		t.Fatal(err)
	}
	f.stop(nil)
	f.wantResult("1 succeeded")
	if err := f.ended(); !errors.Is(err, context.Canceled) {
		t.Errorf("the task returned %v", err)
	}
	f.wantLogged("was not delivered", 0)
}

// The rest of the package uses the fake engine; docker.New("bogus") is what an
// invalid DOCKER_HOST leads to.
func TestUnusableDockerHost(t *testing.T) {
	f := newFixture(t, 0)
	f.server.Sync(f.clock.Now(), f.clock.Now())
	f.task = command.Run(docker.New("bogus"), f.clock, f.server, slog.New(slog.NewJSONHandler(&f.logs, nil)))
	f.startSession(token)
	f.backend.Queue(f.command("1", "stop", "web"))
	f.wantResult("1 rejected: Docker'a ulaşılamıyor")
	f.finish()
}
