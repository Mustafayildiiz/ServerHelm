// Package dockertest provides a fake Docker Engine for tests.
package dockertest

import (
	"context"
	"errors"
	"io"
	"maps"
	"slices"
	"sync"
	"testing"
	"time"

	"github.com/containerd/errdefs"
	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/api/types/events"
	"github.com/moby/moby/client"
)

const eventTimeout = 20 * time.Second

// Labels that make a container visible to ServerHelm.
var Labels = map[string]string{"serverhelm.enable": "true"}

// SecretEnv is in the environment of every fake container. It must not appear
// in requests or logs.
const SecretEnv = "DB_PASSWORD=dockertest-secret"

// Container describes a fake container.
type Container struct {
	Name   string
	Labels map[string]string
	Image  string
	Memory int64
	State  container.ContainerState
	Health container.HealthStatus
}

// Engine is an in-memory Docker Engine. Unlike Docker it ignores the filters,
// so that a test notices when the agent relies on them alone.
type Engine struct {
	t testing.TB

	mu         sync.Mutex
	stopped    bool
	containers map[string]Container // by name
	inspected  []string
	streams    map[*stream]struct{}
}

type stream struct {
	done     <-chan struct{}
	messages chan events.Message
	errs     chan error
}

// New returns a running engine.
func New(t testing.TB, containers ...Container) *Engine {
	e := &Engine{t: t, containers: make(map[string]Container), streams: make(map[*stream]struct{})}
	for _, c := range containers {
		e.containers[c.Name] = c
	}
	return e
}

// Set creates or replaces a container without an event.
func (e *Engine) Set(c Container) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.containers[c.Name] = c
}

// Remove removes a container without an event.
func (e *Engine) Remove(name string) {
	e.mu.Lock()
	defer e.mu.Unlock()
	delete(e.containers, name)
}

// Emit sends an event to every open stream and returns once it was received.
func (e *Engine) Emit(action events.Action) {
	e.t.Helper()
	e.mu.Lock()
	streams := slices.Collect(maps.Keys(e.streams))
	e.mu.Unlock()
	if len(streams) == 0 {
		e.t.Errorf("nobody listens to the event %q", action)
	}
	for _, s := range streams {
		select {
		case s.messages <- events.Message{Type: events.ContainerEventType, Action: action}:
		case <-s.done:
		case <-time.After(eventTimeout):
			e.t.Errorf("timed out sending the event %q", action)
		}
	}
}

// Stop makes every call fail and ends the open streams.
func (e *Engine) Stop() {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.stopped = true
	e.endStreams()
}

// EndStreams ends the open streams while everything else keeps working.
func (e *Engine) EndStreams() {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.endStreams()
}

func (e *Engine) endStreams() {
	for s := range e.streams {
		s.errs <- io.EOF
	}
	clear(e.streams)
}

// Start makes the engine reachable again after Stop.
func (e *Engine) Start() {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.stopped = false
}

// Streams returns the number of open event streams.
func (e *Engine) Streams() int {
	e.mu.Lock()
	defer e.mu.Unlock()
	open := 0
	for s := range e.streams {
		select {
		case <-s.done: // about to be removed
		default:
			open++
		}
	}
	return open
}

// Inspected returns the names of the containers inspected so far.
func (e *Engine) Inspected() []string {
	e.mu.Lock()
	defer e.mu.Unlock()
	return slices.Clone(e.inspected)
}

var errStopped = errors.New("the fake Docker is stopped")

// ContainerList implements docker.Engine. Like Docker it returns only running
// containers unless all are requested.
func (e *Engine) ContainerList(ctx context.Context, options client.ContainerListOptions) (client.ContainerListResult, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if err := e.usable(ctx); err != nil {
		return client.ContainerListResult{}, err
	}
	var result client.ContainerListResult
	for _, name := range slices.Sorted(maps.Keys(e.containers)) {
		c := e.containers[name]
		if options.All || c.State == container.StateRunning {
			result.Items = append(result.Items, container.Summary{ID: id(name), Names: []string{"/" + name}, Labels: c.Labels})
		}
	}
	return result, nil
}

// ContainerInspect implements docker.Engine.
func (e *Engine) ContainerInspect(ctx context.Context, containerID string, _ client.ContainerInspectOptions) (client.ContainerInspectResult, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if err := e.usable(ctx); err != nil {
		return client.ContainerInspectResult{}, err
	}
	for name, c := range e.containers {
		if id(name) != containerID {
			continue
		}
		e.inspected = append(e.inspected, name)
		state := &container.State{Status: c.State}
		if c.Health != "" {
			state.Health = &container.Health{Status: c.Health}
		}
		return client.ContainerInspectResult{Container: container.InspectResponse{
			ID:         containerID,
			Name:       "/" + name,
			Image:      "sha256:0123",
			State:      state,
			Config:     &container.Config{Image: c.Image, Labels: c.Labels, Env: []string{SecretEnv}},
			HostConfig: &container.HostConfig{Resources: container.Resources{Memory: c.Memory}},
		}}, nil
	}
	return client.ContainerInspectResult{}, errdefs.ErrNotFound.WithMessage("no such container")
}

// Events implements docker.Engine. The stream ends when ctx is done or the
// engine is stopped.
func (e *Engine) Events(ctx context.Context, _ client.EventsListOptions) client.EventsResult {
	e.mu.Lock()
	defer e.mu.Unlock()
	s := &stream{done: ctx.Done(), messages: make(chan events.Message), errs: make(chan error, 1)}
	if err := e.usable(ctx); err != nil {
		s.errs <- err
		return client.EventsResult{Messages: s.messages, Err: s.errs}
	}
	e.streams[s] = struct{}{}
	context.AfterFunc(ctx, func() {
		e.mu.Lock()
		defer e.mu.Unlock()
		if _, open := e.streams[s]; open {
			delete(e.streams, s)
			s.errs <- ctx.Err()
		}
	})
	return client.EventsResult{Messages: s.messages, Err: s.errs}
}

func (e *Engine) usable(ctx context.Context) error {
	if e.stopped {
		return errStopped
	}
	return ctx.Err()
}

func id(name string) string {
	return "id-of-" + name
}
