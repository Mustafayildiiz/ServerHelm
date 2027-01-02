// Package remote connects shells to the terminals that users open on their phones, see
// docs/20-terminal.md. It does not know how a shell is started.
package remote

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"sync"
	"time"

	"github.com/coder/websocket"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

const (
	// keyRetry is the pause after the backend refused the key. Only "terminal enable"
	// helps, and it restarts the program.
	keyRetry = time.Minute
	// joinPause keeps the poll from spinning while a session is being joined.
	joinPause = 250 * time.Millisecond
	joinRetry = time.Second

	outputChunk      = 32 << 10
	minSize, maxSize = 2, 500
)

// Shell is a running shell on a terminal.
type Shell interface {
	// Read returns output, and io.EOF after the shell has ended.
	io.Reader
	io.Writer
	Resize(cols, rows int) error
	// Close ends the shell and everything it started, and waits for that.
	Close()
}

// Runner opens a shell for every session that the backend announces.
type Runner struct {
	Client *api.Client
	Key    api.Secret
	Open   func(cols, rows int) (Shell, error)
	Clock  clock.Clock
	Logger *slog.Logger

	mu     sync.Mutex
	joined map[string]bool
}

// Run works until ctx is done, and then closes every shell.
func (r *Runner) Run(ctx context.Context) {
	var sessions sync.WaitGroup
	defer sessions.Wait()
	r.joined = map[string]bool{}
	client := r.Client.Terminal(r.Key)
	var backoff api.Backoff
	state := ""
	report := func(level slog.Level, now string, args ...any) {
		if now != state {
			r.Logger.Log(ctx, level, now, args...)
			state = now
		}
	}
	for ctx.Err() == nil {
		ids, err := client.Poll(ctx)
		if ctx.Err() != nil {
			return
		}
		var apiErr *api.Error
		if errors.As(err, &apiErr) && apiErr.Status == http.StatusUnauthorized {
			report(slog.LevelWarn, "terminal key refused, run: sudo serverhelm-agent terminal enable")
			_ = clock.Sleep(ctx, r.Clock, keyRetry)
			continue
		}
		if err != nil {
			report(slog.LevelWarn, "backend not reachable", "error", err)
			_ = clock.Sleep(ctx, r.Clock, backoff.Next())
			continue
		}
		backoff.Reset()
		report(slog.LevelInfo, "waiting for terminals")
		started := false
		for _, id := range ids {
			if !r.take(id) {
				continue
			}
			started = true
			sessions.Go(func() {
				defer r.release(id)
				r.serve(ctx, client, id)
			})
		}
		if len(ids) > 0 && !started {
			_ = clock.Sleep(ctx, r.Clock, joinPause)
		}
	}
}

func (r *Runner) take(id string) bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.joined[id] {
		return false
	}
	r.joined[id] = true
	return true
}

func (r *Runner) release(id string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	delete(r.joined, id)
}

func (r *Runner) serve(ctx context.Context, client *api.TerminalClient, id string) {
	logger := r.Logger.With("session_id", id)
	conn, err := client.Stream(ctx, id)
	if err != nil {
		logger.Warn("terminal not joined", "error", err)
		_ = clock.Sleep(ctx, r.Clock, joinRetry)
		return
	}
	defer func() { _ = conn.CloseNow() }()

	cols, rows, err := firstSize(ctx, conn)
	if err != nil {
		return // the user never came
	}
	shell, err := r.Open(cols, rows)
	if err != nil {
		logger.Error("shell not started", "error", err)
		_ = conn.Close(websocket.StatusInternalError, "")
		return
	}
	logger.Info("terminal opened")
	var output sync.WaitGroup
	output.Go(func() { sendOutput(ctx, conn, shell) })
	receiveInput(ctx, conn, shell)
	shell.Close() // also ends the output
	output.Wait()
	logger.Info("terminal closed")
}

// sendOutput ends the session when the shell ends.
func sendOutput(ctx context.Context, conn *websocket.Conn, shell Shell) {
	if conn.Write(ctx, websocket.MessageText, []byte(`{"type":"ready"}`)) != nil {
		return
	}
	buf := make([]byte, outputChunk)
	for {
		n, err := shell.Read(buf)
		if n > 0 && conn.Write(ctx, websocket.MessageBinary, buf[:n]) != nil {
			return
		}
		if err != nil {
			_ = conn.Close(websocket.StatusNormalClosure, "")
			return
		}
	}
}

func receiveInput(ctx context.Context, conn *websocket.Conn, shell Shell) {
	for {
		kind, data, err := conn.Read(ctx)
		if err != nil {
			return
		}
		if kind == websocket.MessageBinary {
			if _, err := shell.Write(data); err != nil {
				// The shell is over and its last output still on the way, or it takes no input.
				if !errors.Is(err, io.EOF) {
					return
				}
			}
			continue
		}
		if cols, rows, ok := parseSize(data); ok {
			_ = shell.Resize(cols, rows)
		}
	}
}

func firstSize(ctx context.Context, conn *websocket.Conn) (cols, rows int, err error) {
	for {
		kind, data, err := conn.Read(ctx)
		if err != nil {
			return 0, 0, err
		}
		if kind != websocket.MessageText {
			continue
		}
		if cols, rows, ok := parseSize(data); ok {
			return cols, rows, nil
		}
	}
}

func parseSize(data []byte) (cols, rows int, ok bool) {
	var m struct {
		Type string `json:"type"`
		Cols int    `json:"cols"`
		Rows int    `json:"rows"`
	}
	if json.Unmarshal(data, &m) != nil || m.Type != "resize" {
		return 0, 0, false
	}
	valid := m.Cols >= minSize && m.Cols <= maxSize && m.Rows >= minSize && m.Rows <= maxSize
	return m.Cols, m.Rows, valid
}
