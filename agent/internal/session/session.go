// Package session runs the agent's background tasks for as long as it holds a
// valid agent token.
package session

import (
	"context"
	"errors"
	"log/slog"
	"sync"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// tokenPollInterval is how often the token file is checked. After pairing the
// user is told that the agent connects "within a few seconds".
const tokenPollInterval = 2 * time.Second

// unpairedMessage is defined in docs/18-metinler.md.
const unpairedMessage = "Ajan eşleştirilmemiş. Bekleniyor: sudo serverhelm-agent pair"

// ErrTokenGone is the cause (context.Cause) of a session that ended because its
// token was revoked, replaced or removed. The token must not be used any more,
// not even for a last request. When the agent is stopped the cause is another
// one.
var ErrTokenGone = errors.New("agent token is no longer in use")

// Task is a loop that talks to the backend. client is bound to the token of the
// current session.
//
// A task runs until ctx is done. It handles its own retries, with one
// exception: when a request fails with an error for which api.IsRevoked is
// true, it must return that error. This ends the session and stops every task.
type Task func(ctx context.Context, client *api.AgentClient) error

// Runner starts the tasks whenever a usable token appears and stops them when
// the token is revoked, replaced or removed.
type Runner struct {
	Client *api.Client
	Store  *tokenstore.Store
	Clock  clock.Clock
	Logger *slog.Logger
	Tasks  []Task
}

// Run blocks until ctx is done. A missing or revoked token does not end it: it
// sends no requests and waits for the pair command to write a new token.
func (r *Runner) Run(ctx context.Context) {
	var revoked api.Secret
	warned := false
	for ctx.Err() == nil {
		token, err := r.Store.Load()
		if err == nil && token != revoked {
			warned = false
			if r.RunSession(ctx, token) {
				revoked = token
			}
			continue
		}

		if !warned {
			warned = true
			if err == nil {
				err = errors.New("agent token was revoked")
			}
			r.Logger.Warn(unpairedMessage, "reason", err)
		}
		if clock.Sleep(ctx, r.Clock, tokenPollInterval) != nil {
			return
		}
	}
}

// RunSession runs the tasks until ctx is done, the token file changes or the
// backend revokes the token. It returns true in the last case.
func (r *Runner) RunSession(ctx context.Context, token api.Secret) (revoked bool) {
	ctx, cancel := context.WithCancelCause(ctx)
	defer cancel(nil)

	client := r.Client.Agent(token)
	results := make(chan error, len(r.Tasks))
	var wg sync.WaitGroup
	for _, task := range r.Tasks {
		wg.Go(func() { results <- task(ctx, client) })
	}
	wg.Go(func() {
		// Without effect when the agent is being stopped: the first cause counts.
		defer cancel(ErrTokenGone)
		r.waitForTokenChange(ctx, token)
	})
	go func() {
		wg.Wait()
		close(results)
	}()

	for err := range results {
		if api.IsRevoked(err) {
			revoked = true
			cancel(ErrTokenGone)
		} else if ctx.Err() == nil {
			r.Logger.Error("background task ended unexpectedly", "error", err)
		}
	}
	return revoked
}

// waitForTokenChange returns when the token file no longer holds token.
func (r *Runner) waitForTokenChange(ctx context.Context, token api.Secret) {
	for clock.Sleep(ctx, r.Clock, tokenPollInterval) == nil {
		current, err := r.Store.Load()
		if err != nil && !errors.Is(err, tokenstore.ErrNoToken) {
			// The file cannot be read right now; the known token still works.
			continue
		}
		if current != token {
			return
		}
	}
}
