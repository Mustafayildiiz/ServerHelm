package docker

import (
	"context"
	"errors"
	"fmt"
	"io"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/containerd/errdefs"
	"github.com/moby/moby/api/pkg/stdcopy"
	"github.com/moby/moby/client"
)

const (
	// stopGraceSeconds is fixed by docs/moduller/komut-kuyrugu.md. After that
	// Docker kills the container.
	stopGraceSeconds = 10
	// actionTimeout leaves time to deliver the result within the 120 seconds
	// that the backend waits for it.
	actionTimeout = 60 * time.Second

	defaultLogLines = 200
	maxLogLines     = 500
	maxLogBytes     = 64 << 10
)

var (
	// ErrUnreachable means that there was no answer from Docker.
	ErrUnreachable = errors.New("docker is not reachable")
	// ErrNotFound means that there is no container with the name.
	ErrNotFound = errors.New("container not found")
	// ErrNotLabeled means that the container does not have the label
	// serverhelm.enable=true.
	ErrNotLabeled = errors.New("container is not labeled")
)

// DaemonError is an error message that Docker answered with.
type DaemonError struct {
	Message string
}

// Error implements error.
func (e *DaemonError) Error() string {
	return e.Message
}

// Container is a container that had the label when Find returned it. It is the
// only way to the operations that change or read a container.
type Container struct {
	engine Engine
	id     string
	tty    bool
}

// containerName is the pattern Docker uses for names. Anything else could also
// lead to another path of the Docker API.
var containerName = regexp.MustCompile(`^[a-zA-Z0-9][a-zA-Z0-9_.-]+$`)

// Find returns the labeled container with exactly this name. The error is
// ErrNotFound, ErrNotLabeled, ErrUnreachable or a *DaemonError.
func Find(ctx context.Context, engine Engine, name string) (*Container, error) {
	if !containerName.MatchString(name) {
		return nil, ErrNotFound
	}
	ctx, cancel := context.WithTimeout(ctx, requestTimeout)
	defer cancel()

	result, err := engine.ContainerInspect(ctx, name, client.ContainerInspectOptions{})
	if errdefs.IsNotFound(err) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, explain(err)
	}
	c := result.Container
	// Docker also accepts an ID and the beginning of an ID.
	if c.ID == "" || c.Config == nil || c.Name != "/"+name {
		return nil, ErrNotFound
	}
	// A list that cannot be read shares nothing.
	if names, _ := sharedNames(engine); !enabled(c.Config.Labels) && !names[name] {
		return nil, ErrNotLabeled
	}
	// The ID, unlike the name, never refers to another container later on.
	return &Container{engine: engine, id: c.ID, tty: c.Config.Tty}, nil
}

// Start starts the container. Like Stop it succeeds when there is nothing to do.
func (c *Container) Start(ctx context.Context) error {
	ctx, cancel := context.WithTimeout(ctx, actionTimeout)
	defer cancel()
	_, err := c.engine.ContainerStart(ctx, c.id, client.ContainerStartOptions{})
	return explain(err)
}

// Stop stops the container.
func (c *Container) Stop(ctx context.Context) error {
	ctx, cancel := context.WithTimeout(ctx, actionTimeout)
	defer cancel()
	grace := stopGraceSeconds
	_, err := c.engine.ContainerStop(ctx, c.id, client.ContainerStopOptions{Timeout: &grace})
	return explain(err)
}

// Restart stops the container if necessary and starts it.
func (c *Container) Restart(ctx context.Context) error {
	ctx, cancel := context.WithTimeout(ctx, actionTimeout)
	defer cancel()
	grace := stopGraceSeconds
	_, err := c.engine.ContainerRestart(ctx, c.id, client.ContainerRestartOptions{Timeout: &grace})
	return explain(err)
}

// Logs returns the end of the container's output, at most 500 lines and 64 KB
// of valid UTF-8 without NUL characters. lines may ask for less; if it is not
// positive the default of docs/11-api-sozlesmesi.md is used.
//
// The output may contain secrets and must not be logged.
func (c *Container) Logs(ctx context.Context, lines int) (string, error) {
	if lines <= 0 {
		lines = defaultLogLines
	}
	lines = min(lines, maxLogLines)

	ctx, cancel := context.WithTimeout(ctx, requestTimeout)
	defer cancel()
	stream, err := c.engine.ContainerLogs(ctx, c.id, client.ContainerLogsOptions{
		ShowStdout: true, ShowStderr: true, Tail: strconv.Itoa(lines),
	})
	if err != nil {
		return "", explain(err)
	}
	defer stream.Close()

	var tail tailBuffer
	if c.tty {
		_, err = io.Copy(&tail, stream)
	} else {
		// One buffer for both streams keeps them in the original order.
		_, err = stdcopy.StdCopy(&tail, &tail, stream)
	}
	if err != nil {
		return "", explain(err)
	}
	return lastLines(cleanText(tail.bytes()), lines), nil
}

// explain turns an error of the client into a *DaemonError if Docker answered
// and into ErrUnreachable otherwise.
func explain(err error) error {
	if err == nil {
		return nil
	}
	for _, prefix := range []string{
		"Error response from daemon: ",  // package client
		"error from daemon in stream: ", // package stdcopy
	} {
		if message, ok := strings.CutPrefix(err.Error(), prefix); ok {
			return &DaemonError{Message: message}
		}
	}
	return fmt.Errorf("%w: %w", ErrUnreachable, err)
}

// tailBuffer keeps the last maxLogBytes bytes written to it.
type tailBuffer struct {
	data []byte
}

// Write implements io.Writer.
func (b *tailBuffer) Write(p []byte) (int, error) {
	b.data = append(b.data, p...)
	if len(b.data) > 2*maxLogBytes { // not on every write, it moves the data
		b.data = append(b.data[:0], b.bytes()...)
	}
	return len(p), nil
}

func (b *tailBuffer) bytes() []byte {
	return b.data[max(0, len(b.data)-maxLogBytes):]
}

// cleanText removes what is not valid UTF-8, including a character that was cut
// in half. NUL is valid, but PostgreSQL cannot store it. Nothing is inserted,
// so that the text does not become longer.
func cleanText(b []byte) string {
	return strings.ReplaceAll(strings.ToValidUTF8(string(b), ""), "\x00", "")
}

func lastLines(s string, n int) string {
	for i := len(strings.TrimSuffix(s, "\n")) - 1; i >= 0; i-- {
		if s[i] != '\n' {
			continue
		}
		if n--; n == 0 {
			return s[i+1:]
		}
	}
	return s
}
