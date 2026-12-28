// Package dockertest provides a fake Docker Engine for tests.
package dockertest

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"maps"
	"slices"
	"strings"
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
	// ID is "id-of-" and the name if it is not set.
	ID   string
	TTY  bool
	Logs []Output
}

func (c Container) id() string {
	if c.ID != "" {
		return c.ID
	}
	return "id-of-" + c.Name
}

// Output is something a container wrote. Without a TTY Docker sends each one as
// a frame that says whether it went to stderr.
type Output struct {
	Stderr bool
	Text   string
}

// Engine is an in-memory Docker Engine. Unlike Docker it ignores filters and
// the requested number of log lines, so that a test notices when the agent
// relies on them alone.
type Engine struct {
	t testing.TB

	mu         sync.Mutex
	stopped    bool
	containers map[string]Container // by name
	calls      []string
	onCall     func(ctx context.Context, call string) error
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
	if e.Streams() == 0 {
		e.t.Errorf("nobody listens to the event %q", action)
	}
	e.emit(action)
}

// EmitFor sends an event that names its container, as Docker does.
func (e *Engine) EmitFor(action events.Action, name string) {
	e.t.Helper()
	if e.Streams() == 0 {
		e.t.Errorf("nobody listens to the event %q", action)
	}
	e.mu.Lock()
	attributes := maps.Clone(e.containers[name].Labels)
	e.mu.Unlock()
	if attributes == nil {
		attributes = map[string]string{}
	}
	attributes["name"] = name
	e.send(events.Message{Type: events.ContainerEventType, Action: action, Actor: events.Actor{Attributes: attributes}})
}

func (e *Engine) emit(action events.Action) {
	e.send(events.Message{Type: events.ContainerEventType, Action: action})
}

func (e *Engine) send(message events.Message) {
	e.mu.Lock()
	streams := slices.Collect(maps.Keys(e.streams))
	e.mu.Unlock()
	for _, s := range streams {
		select {
		case s.messages <- message:
		case <-s.done:
		case <-time.After(eventTimeout):
			e.t.Errorf("timed out sending the event %q", message.Action)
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

// Calls returns every call so far except those for event streams, for example
// "list", "inspect web", "start web", "stop web 10s", "restart web 10s" or
// "logs web 200". A container is called by its name even if the caller used the
// ID. Failed calls are included.
func (e *Engine) Calls() []string {
	e.mu.Lock()
	defer e.mu.Unlock()
	return slices.Clone(e.calls)
}

// Inspected returns the names of the containers inspected so far.
func (e *Engine) Inspected() []string {
	var names []string
	for _, call := range e.Calls() {
		if name, ok := strings.CutPrefix(call, "inspect "); ok {
			names = append(names, name)
		}
	}
	return names
}

// OnCall makes the engine call f before it answers a call that concerns a
// container. The call is given as in Calls. If f returns an error the call
// fails with it. f may block and may use the engine.
func (e *Engine) OnCall(f func(ctx context.Context, call string) error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.onCall = f
}

// Error returns what the client returns when Docker answers with a message.
func Error(message string) error {
	return errdefs.ErrInternal.WithMessage("Error response from daemon: " + message)
}

var errStopped = errors.New("the fake Docker is stopped")

// ContainerList implements docker.Engine. Like Docker it returns only running
// containers unless all are requested.
func (e *Engine) ContainerList(ctx context.Context, options client.ContainerListOptions) (client.ContainerListResult, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.calls = append(e.calls, "list")
	if err := e.usable(ctx); err != nil {
		return client.ContainerListResult{}, err
	}
	var result client.ContainerListResult
	for _, name := range slices.Sorted(maps.Keys(e.containers)) {
		c := e.containers[name]
		if options.All || c.State == container.StateRunning {
			result.Items = append(result.Items, container.Summary{ID: c.id(), Names: []string{"/" + name}, Labels: c.Labels, State: c.State})
		}
	}
	return result, nil
}

// begin records a call and finds its container. Like Docker it accepts an ID, a
// name and the beginning of an ID, in this order.
func (e *Engine) begin(ctx context.Context, ref, operation, detail string) (Container, error) {
	e.mu.Lock()
	c, found := e.find(ref)
	name := ref
	if found {
		name = c.Name
	}
	call := strings.TrimSpace(operation + " " + name + " " + detail)
	e.calls = append(e.calls, call)
	onCall := e.onCall
	e.mu.Unlock()

	if onCall != nil {
		if err := onCall(ctx, call); err != nil {
			return Container{}, err
		}
	}

	e.mu.Lock()
	defer e.mu.Unlock()
	if err := e.usable(ctx); err != nil {
		return Container{}, err
	}
	// Again, because onCall may have changed something.
	if c, found = e.find(ref); !found {
		return Container{}, errdefs.ErrNotFound.WithMessage("Error response from daemon: No such container: " + ref)
	}
	return c, nil
}

func (e *Engine) find(ref string) (Container, bool) {
	matches := []func(Container) bool{
		func(c Container) bool { return c.id() == ref },
		func(c Container) bool { return c.Name == ref },
		func(c Container) bool { return strings.HasPrefix(c.id(), ref) },
	}
	for _, match := range matches {
		for _, c := range e.containers {
			if match(c) {
				return c, true
			}
		}
	}
	return Container{}, false
}

// ContainerInspect implements docker.Engine.
func (e *Engine) ContainerInspect(ctx context.Context, containerID string, _ client.ContainerInspectOptions) (client.ContainerInspectResult, error) {
	c, err := e.begin(ctx, containerID, "inspect", "")
	if err != nil {
		return client.ContainerInspectResult{}, err
	}
	state := &container.State{Status: c.State}
	if c.Health != "" {
		state.Health = &container.Health{Status: c.Health}
	}
	return client.ContainerInspectResult{Container: container.InspectResponse{
		ID:         c.id(),
		Name:       "/" + c.Name,
		Image:      "sha256:0123",
		State:      state,
		Config:     &container.Config{Image: c.Image, Labels: c.Labels, Tty: c.TTY, Env: []string{SecretEnv}},
		HostConfig: &container.HostConfig{Resources: container.Resources{Memory: c.Memory}},
	}}, nil
}

// ContainerStart implements docker.Engine.
func (e *Engine) ContainerStart(ctx context.Context, containerID string, _ client.ContainerStartOptions) (client.ContainerStartResult, error) {
	c, err := e.begin(ctx, containerID, "start", "")
	if err == nil && c.State != container.StateRunning {
		e.change(c, container.StateRunning, events.ActionStart)
	}
	return client.ContainerStartResult{}, err
}

// ContainerStop implements docker.Engine.
func (e *Engine) ContainerStop(ctx context.Context, containerID string, options client.ContainerStopOptions) (client.ContainerStopResult, error) {
	c, err := e.begin(ctx, containerID, "stop", grace(options.Timeout))
	if err == nil && c.State == container.StateRunning {
		e.change(c, container.StateExited, events.ActionStop)
	}
	return client.ContainerStopResult{}, err
}

// ContainerRestart implements docker.Engine.
func (e *Engine) ContainerRestart(ctx context.Context, containerID string, options client.ContainerRestartOptions) (client.ContainerRestartResult, error) {
	c, err := e.begin(ctx, containerID, "restart", grace(options.Timeout))
	if err == nil {
		e.change(c, container.StateRunning, events.ActionRestart)
	}
	return client.ContainerRestartResult{}, err
}

// ContainerLogs implements docker.Engine.
func (e *Engine) ContainerLogs(ctx context.Context, containerID string, options client.ContainerLogsOptions) (client.ContainerLogsResult, error) {
	c, err := e.begin(ctx, containerID, "logs", options.Tail)
	if err != nil {
		return nil, err
	}
	var data bytes.Buffer
	for _, output := range c.Logs {
		switch {
		case c.TTY:
			data.WriteString(output.Text)
		case output.Stderr && options.ShowStderr:
			data.Write(frame(2, output.Text))
		case !output.Stderr && options.ShowStdout:
			data.Write(frame(1, output.Text))
		}
	}
	return io.NopCloser(&data), nil
}

func (e *Engine) change(c Container, state container.ContainerState, action events.Action) {
	c.State = state
	e.Set(c)
	e.emit(action)
}

func grace(seconds *int) string {
	if seconds == nil {
		return "default"
	}
	return fmt.Sprintf("%ds", *seconds)
}

// frame is the format that Docker uses for the output of a container without a
// TTY.
func frame(stream byte, text string) []byte {
	header := []byte{stream, 0, 0, 0}
	header = binary.BigEndian.AppendUint32(header, uint32(len(text)))
	return append(header, text...)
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
