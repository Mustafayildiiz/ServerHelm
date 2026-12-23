package main

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"math/rand/v2"
	"strconv"
	"sync"
	"time"

	"github.com/containerd/errdefs"
	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/api/types/events"
	"github.com/moby/moby/client"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

const (
	// operationTime is how long it takes to start or to stop a service, so that
	// a command can be seen while it is being executed.
	operationTime = 2 * time.Second
	// logInterval is the time between two lines of the made-up logs.
	logInterval = 10 * time.Second
)

// Docker's prefix makes package docker pass the text on to the user.
var errFailRate = errdefs.ErrInternal.WithMessage("Error response from daemon: Simülatör: komut bilerek başarısız oldu (--fail-rate)")

type service struct {
	name    string
	kind    api.ServiceKind
	image   string
	memory  int64 // limit in bytes, 0 means none
	running bool
	since   time.Time // of the last change of running
	logs    []string
}

// engine stands in for Docker. It implements docker.Engine in memory, which
// makes the service list and the commands of the real agent work unchanged.
type engine struct {
	clock    clock.Clock
	failRate float64

	mu       sync.Mutex
	services []*service
	changed  chan events.Message // of the current subscriber
}

// newEngine returns the services of docs/12-kurulum-ve-yayin.md, which are the
// same in the seed data of the backend and in the examples of the mobile app.
func newEngine(clk clock.Clock, failRate float64) *engine {
	now := clk.Now()
	return &engine{clock: clk, failRate: failRate, services: []*service{
		{
			name: "minecraft", kind: api.KindGameServer, image: "itzg/minecraft-server",
			memory: 2 << 30, running: true, since: now,
			logs: []string{
				"[Server thread/INFO]: Saving the game (this may take a moment!)",
				"[Server thread/INFO]: Saved the game",
				"[Server thread/INFO]: Alex joined the game",
				"[Server thread/WARN]: Can't keep up! Is the server overloaded? Running 2140ms or 42 ticks behind",
				"[Server thread/INFO]: Alex left the game",
			},
		},
		{
			name: "jellyfin", kind: api.KindContainer, image: "jellyfin/jellyfin",
			running: true, since: now,
			logs: []string{
				"[INF] Playback started",
				"[INF] Scan Media Library completed after 0 minute(s) and 12 seconds",
				"[WRN] Slow HTTP response from /Items in 0:00:01.2",
				"[INF] Playback stopped",
			},
		},
		{
			name: "nextcloud", kind: api.KindContainer, image: "nextcloud",
			memory: 1 << 30, since: now,
			logs: []string{
				`"GET /status.php HTTP/1.1" 200 1024`,
				`"PROPFIND /remote.php/dav/files/ HTTP/1.1" 207 4096`,
				`"GET /cron.php HTTP/1.1" 200 512`,
			},
		},
	}}
}

// set starts or stops a service at once and tells docker.Sync about the change.
// It returns false if there is no such service.
func (e *engine) set(name string, running bool) bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	s := e.find(name)
	if s == nil {
		return false
	}
	if s.running != running {
		s.running, s.since = running, e.clock.Now()
		select {
		case e.changed <- events.Message{Type: events.ContainerEventType}:
		default: // nobody listens, or the last event has not been read yet
		}
	}
	return true
}

// find needs e.mu. The ID of a service is its name.
func (e *engine) find(id string) *service {
	for _, s := range e.services {
		if s.name == id {
			return s
		}
	}
	return nil
}

// execute brings a service into each of the given states, unless --fail-rate
// makes the command fail before anything has changed.
func (e *engine) execute(ctx context.Context, id string, running ...bool) error {
	if rand.Float64() < e.failRate {
		return errFailRate
	}
	for _, target := range running {
		e.mu.Lock()
		s := e.find(id)
		done := s != nil && s.running == target
		e.mu.Unlock()
		if done {
			continue
		}
		if err := clock.Sleep(ctx, e.clock, operationTime); err != nil {
			return err
		}
		if !e.set(id, target) {
			return notFound(id)
		}
	}
	return nil
}

func notFound(id string) error {
	return errdefs.ErrNotFound.WithMessage("Error response from daemon: No such container: " + id)
}

// ContainerList implements docker.Engine.
func (e *engine) ContainerList(context.Context, client.ContainerListOptions) (client.ContainerListResult, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	var result client.ContainerListResult
	for _, s := range e.services {
		result.Items = append(result.Items, container.Summary{ID: s.name, Labels: s.labels()})
	}
	return result, nil
}

// ContainerInspect implements docker.Engine.
func (e *engine) ContainerInspect(_ context.Context, id string, _ client.ContainerInspectOptions) (client.ContainerInspectResult, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	s := e.find(id)
	if s == nil {
		return client.ContainerInspectResult{}, notFound(id)
	}
	state := container.StateExited
	if s.running {
		state = container.StateRunning
	}
	return client.ContainerInspectResult{Container: container.InspectResponse{
		ID:    s.name,
		Name:  "/" + s.name,
		State: &container.State{Status: state},
		// With a TTY the logs are plain text.
		Config:     &container.Config{Image: s.image, Labels: s.labels(), Tty: true},
		HostConfig: &container.HostConfig{Resources: container.Resources{Memory: s.memory}},
	}}, nil
}

func (s *service) labels() map[string]string {
	return map[string]string{"serverhelm.enable": "true", "serverhelm.kind": string(s.kind)}
}

// ContainerStart implements docker.Engine.
func (e *engine) ContainerStart(ctx context.Context, id string, _ client.ContainerStartOptions) (client.ContainerStartResult, error) {
	return client.ContainerStartResult{}, e.execute(ctx, id, true)
}

// ContainerStop implements docker.Engine.
func (e *engine) ContainerStop(ctx context.Context, id string, _ client.ContainerStopOptions) (client.ContainerStopResult, error) {
	return client.ContainerStopResult{}, e.execute(ctx, id, false)
}

// ContainerRestart implements docker.Engine.
func (e *engine) ContainerRestart(ctx context.Context, id string, _ client.ContainerRestartOptions) (client.ContainerRestartResult, error) {
	return client.ContainerRestartResult{}, e.execute(ctx, id, false, true)
}

// ContainerLogs implements docker.Engine. The lines depend only on their time,
// so two requests agree on the lines they have in common. A stopped service
// writes nothing.
func (e *engine) ContainerLogs(ctx context.Context, id string, options client.ContainerLogsOptions) (client.ContainerLogsResult, error) {
	if err := e.execute(ctx, id); err != nil {
		return nil, err
	}
	lines, err := strconv.Atoi(options.Tail)
	if err != nil {
		return nil, fmt.Errorf("read tail: %w", err)
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	s := e.find(id)
	if s == nil {
		return nil, notFound(id)
	}
	last := s.since
	if s.running {
		last = e.clock.Now()
	}
	var output bytes.Buffer
	for i := lines - 1; i >= 0; i-- {
		at := last.Truncate(logInterval).Add(-time.Duration(i) * logInterval)
		text := s.logs[int(at.Unix()/int64(logInterval/time.Second))%len(s.logs)]
		fmt.Fprintf(&output, "%s %s\n", at.Format(time.RFC3339), text)
	}
	return io.NopCloser(&output), nil
}

// Events implements docker.Engine. There is one subscriber at a time,
// docker.Sync, and it only needs to know that something has changed. The buffer
// keeps a change that happens while it sends a list.
func (e *engine) Events(context.Context, client.EventsListOptions) client.EventsResult {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.changed = make(chan events.Message, 1)
	return client.EventsResult{Messages: e.changed}
}
