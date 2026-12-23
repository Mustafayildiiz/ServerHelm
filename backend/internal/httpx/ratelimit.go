package httpx

import (
	"net/http"
	"sync"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

// RateLimiter is an in-memory sliding-window rate limiter driven by a Clock.
type RateLimiter struct {
	clk    clock.Clock
	limit  int
	window time.Duration

	mu          sync.Mutex
	hits        map[string][]time.Time
	lastCleanup time.Time
}

// NewRateLimiter creates a RateLimiter allowing at most limit events per window.
func NewRateLimiter(clk clock.Clock, limit int, window time.Duration) *RateLimiter {
	if clk == nil {
		clk = clock.System{}
	}
	return &RateLimiter{
		clk:         clk,
		limit:       limit,
		window:      window,
		hits:        make(map[string][]time.Time),
		lastCleanup: clk.Now(),
	}
}

// Allow reports whether key may proceed now. When denied, retryAfter indicates
// how long the caller should wait before retrying.
func (rl *RateLimiter) Allow(key string) (bool, time.Duration) {
	now := rl.clk.Now()
	cutoff := now.Add(-rl.window)

	rl.mu.Lock()
	defer rl.mu.Unlock()

	if now.Sub(rl.lastCleanup) >= rl.window {
		rl.cleanupLocked(cutoff)
		rl.lastCleanup = now
	}

	entries := pruneBefore(rl.hits[key], cutoff)
	if len(entries) >= rl.limit {
		rl.hits[key] = entries
		retryAfter := entries[0].Add(rl.window).Sub(now)
		if retryAfter < time.Second {
			retryAfter = time.Second
		}
		return false, retryAfter
	}

	rl.hits[key] = append(entries, now)
	return true, 0
}

// Refund gives back the most recent event recorded for key. Callers use it when
// only some outcomes count, e.g. reserve before a login and refund on success.
func (rl *RateLimiter) Refund(key string) {
	rl.mu.Lock()
	defer rl.mu.Unlock()

	entries := rl.hits[key]
	if len(entries) <= 1 {
		delete(rl.hits, key)
		return
	}
	rl.hits[key] = entries[:len(entries)-1]
}

func (rl *RateLimiter) cleanupLocked(cutoff time.Time) {
	for k, entries := range rl.hits {
		pruned := pruneBefore(entries, cutoff)
		if len(pruned) == 0 {
			delete(rl.hits, k)
		} else {
			rl.hits[k] = pruned
		}
	}
}

func pruneBefore(entries []time.Time, cutoff time.Time) []time.Time {
	idx := 0
	for idx < len(entries) && !entries[idx].After(cutoff) {
		idx++
	}
	if idx == 0 {
		return entries
	}
	return append(entries[:0], entries[idx:]...)
}

// RateLimit wraps next with a sliding-window rate limiter keyed by keyFn.
func RateLimit(limiter *RateLimiter, keyFn func(*http.Request) string) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			allowed, retryAfter := limiter.Allow(keyFn(r))
			if !allowed {
				WriteError(w, r, apperr.RateLimited(retryAfter))
				return
			}
			next.ServeHTTP(w, r)
		})
	}
}
