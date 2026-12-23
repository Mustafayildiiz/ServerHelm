package session

import (
	"context"
	"errors"
	"log/slog"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// The heartbeat scenarios are tested through the run command in cmd/agent. This
// test covers what later tasks rely on: one revoked task stops the others, and
// a task that ends on its own does not end the session.
func TestTasksShareTheSession(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	backend := apitest.New(t)
	client, err := api.New(backend.URL(), "test")
	if err != nil {
		t.Fatal(err)
	}
	store := tokenstore.New(t.TempDir())
	if err := store.Save("shagt_session"); err != nil {
		t.Fatal(err)
	}

	var logs apitest.Output
	revoke, otherStopped := make(chan struct{}), make(chan struct{})
	runner := Runner{
		Client: client,
		Store:  store,
		Clock:  clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
		Logger: slog.New(slog.NewJSONHandler(&logs, nil)),
		Tasks: []Task{
			func(context.Context, *api.AgentClient) error { return errors.New("broken task") },
			func(ctx context.Context, _ *api.AgentClient) error {
				<-ctx.Done()
				close(otherStopped)
				return ctx.Err()
			},
			func(ctx context.Context, client *api.AgentClient) error {
				select {
				case <-revoke:
				case <-ctx.Done():
					return ctx.Err()
				}
				// The backend does not know the token and answers agent_revoked.
				_, err := client.Heartbeat(ctx, api.HeartbeatRequest{})
				return err
			},
		},
	}
	done := make(chan struct{})
	go func() {
		defer close(done)
		runner.Run(ctx)
	}()

	logs.WaitFor(t, "broken task", 1)
	select {
	case <-otherStopped:
		t.Fatal("a broken task stopped the session")
	default:
	}
	close(revoke)
	<-otherStopped
	logs.WaitFor(t, unpairedMessage, 1)
	cancel()
	<-done
}

// A task that is about to finish something needs to know whether the token may
// still be used.
func TestCauseOfTheEnd(t *testing.T) {
	const token = "shagt_cause"
	tests := []struct {
		name string
		end  func(backend *apitest.Backend, store *tokenstore.Store, stop func()) error
		gone bool
	}{
		{"agent is stopped", func(_ *apitest.Backend, _ *tokenstore.Store, stop func()) error { stop(); return nil }, false},
		{"token is revoked", func(b *apitest.Backend, _ *tokenstore.Store, _ func()) error { b.RevokeAll(); return nil }, true},
		{"token is replaced", func(_ *apitest.Backend, s *tokenstore.Store, _ func()) error { return s.Save("shagt_other") }, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			ctx, stop := context.WithCancel(context.Background())
			defer stop()
			backend := apitest.New(t)
			backend.AddToken(token)
			client, err := api.New(backend.URL(), "test")
			if err != nil {
				t.Fatal(err)
			}
			store := tokenstore.New(t.TempDir())
			if err := store.Save(token); err != nil {
				t.Fatal(err)
			}
			clk := clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC))
			var logs apitest.Output
			logger := slog.New(slog.NewJSONHandler(&logs, nil))
			causes := make(chan error, 2) // the replaced token starts a second session
			runner := Runner{
				Client: client,
				Store:  store,
				Clock:  clk,
				Logger: logger,
				Tasks: []Task{
					Heartbeat(clk, clock.NewServer(clk), logger, func() api.HeartbeatRequest { return api.HeartbeatRequest{} }),
					func(ctx context.Context, _ *api.AgentClient) error {
						<-ctx.Done()
						causes <- context.Cause(ctx)
						return ctx.Err()
					},
				},
			}
			done := make(chan struct{})
			go func() {
				defer close(done)
				runner.Run(ctx)
			}()

			// The heartbeat and the check of the token file.
			if err := clk.BlockUntil(ctx, 2); err != nil {
				t.Fatal(err)
			}
			if err := tt.end(backend, store, stop); err != nil {
				t.Fatal(err)
			}
			clk.Advance(heartbeatInterval)
			if cause := <-causes; errors.Is(cause, ErrTokenGone) != tt.gone {
				t.Errorf("cause = %v", cause)
			}
			stop()
			<-done
		})
	}
}
