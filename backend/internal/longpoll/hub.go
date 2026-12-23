// Package longpoll lets HTTP requests wait for news. Waiters are kept in memory,
// because the backend runs as a single instance (docs/03-mimari.md).
package longpoll

import (
	"context"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

// MaxWait is how long the agent API may hold a request open.
const MaxWait = 25 * time.Second

// Hub connects waiting requests with the code that has news for them.
type Hub struct {
	clk       clock.Clock
	closing   chan struct{}
	closeOnce sync.Once

	mu      sync.Mutex
	waiters map[uuid.UUID]map[chan struct{}]struct{}
}

// NewHub returns a Hub that measures waits with clk.
func NewHub(clk clock.Clock) *Hub {
	return &Hub{clk: clk, closing: make(chan struct{}), waiters: map[uuid.UUID]map[chan struct{}]struct{}{}}
}

// Poll calls check at once, after every Wake of key, and a last time when wait is
// over. It returns as soon as check reports that it is done or fails.
//
// It also returns nil without news when the client hangs up or the server shuts
// down. The caller then answers with the state its last check found. check must not
// keep a transaction or connection open between calls.
func (h *Hub) Poll(ctx context.Context, key uuid.UUID, wait time.Duration, check func(ctx context.Context) (done bool, err error)) error {
	woken := h.subscribe(key) // before the first check, so that no news is missed
	defer h.unsubscribe(key, woken)

	if done, err := check(ctx); done || err != nil || wait <= 0 {
		return err
	}
	timer := h.clk.NewTimer(wait)
	defer timer.Stop()
	for {
		select {
		case <-woken:
			if done, err := check(ctx); done || err != nil {
				return err
			}
		case <-timer.C:
			_, err := check(ctx)
			return err
		case <-ctx.Done():
			return nil
		case <-h.closing:
			return nil
		}
	}
}

// Wake makes every current Poll of key check again. Call it after the news has been
// committed. It never blocks.
func (h *Hub) Wake(key uuid.UUID) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for woken := range h.waiters[key] {
		select {
		case woken <- struct{}{}:
		default: // already has a wake-up it has not seen yet
		}
	}
}

// Close ends all waits, now and in the future, so that they do not hold up a
// shutdown.
func (h *Hub) Close() {
	h.closeOnce.Do(func() { close(h.closing) })
}

func (h *Hub) subscribe(key uuid.UUID) chan struct{} {
	h.mu.Lock()
	defer h.mu.Unlock()
	woken := make(chan struct{}, 1)
	if h.waiters[key] == nil {
		h.waiters[key] = map[chan struct{}]struct{}{}
	}
	h.waiters[key][woken] = struct{}{}
	return woken
}

func (h *Hub) unsubscribe(key uuid.UUID, woken chan struct{}) {
	h.mu.Lock()
	defer h.mu.Unlock()
	delete(h.waiters[key], woken)
	if len(h.waiters[key]) == 0 {
		delete(h.waiters, key)
	}
}
