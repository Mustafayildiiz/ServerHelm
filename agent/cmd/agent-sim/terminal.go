package main

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"log/slog"
	"sync"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/remote"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
)

const endOfInput = 4 // Ctrl+D

// echoTerminal enables the terminal and opens echoes instead of shells.
func echoTerminal(client *api.Client, clk clock.Clock, logger *slog.Logger) session.Task {
	return func(ctx context.Context, agent *api.AgentClient) error {
		var backoff api.Backoff
		for {
			key, err := agent.EnableTerminal(ctx)
			if err == nil {
				runner := remote.Runner{
					Client: client, Key: key, Clock: clk, Logger: logger,
					Open: func(cols, rows int) (remote.Shell, error) { return newEcho(cols, rows), nil },
				}
				runner.Run(ctx)
				return ctx.Err()
			}
			if api.IsRevoked(err) {
				return err
			}
			logger.Warn("terminal not enabled", "error", err)
			if err := clock.Sleep(ctx, clk, backoff.Next()); err != nil {
				return err
			}
		}
	}
}

// echo is a terminal without a shell: it shows what is typed. Ctrl+D ends it.
type echo struct {
	mu      sync.Mutex
	changed *sync.Cond
	output  bytes.Buffer
	ended   bool
}

func newEcho(cols, rows int) *echo {
	e := &echo{}
	e.changed = sync.NewCond(&e.mu)
	e.print("\x1b[32mSimülatör terminali\x1b[0m: yazdığın geri yazılır, Ctrl+D kapatır.\r\n")
	_ = e.Resize(cols, rows)
	return e
}

func (e *echo) print(text string) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.output.WriteString(text)
	e.changed.Broadcast()
}

func (e *echo) Read(p []byte) (int, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	for e.output.Len() == 0 && !e.ended {
		e.changed.Wait()
	}
	return e.output.Read(p) // io.EOF when there is nothing left
}

func (e *echo) Write(p []byte) (int, error) {
	typed, _, end := bytes.Cut(p, []byte{endOfInput})
	e.print(string(bytes.ReplaceAll(typed, []byte("\r"), []byte("\r\n$ "))))
	if end {
		e.Close()
		return len(typed), io.EOF
	}
	return len(p), nil
}

func (e *echo) Resize(cols, rows int) error {
	e.print(fmt.Sprintf("[%d×%d]\r\n$ ", cols, rows))
	return nil
}

func (e *echo) Close() {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.ended = true
	e.changed.Broadcast()
}
