// Package clock abstracts wall-clock time so tests can advance time without sleeping.
package clock

import (
	"context"
	"fmt"
	"sync"
	"time"
)

// Clock tells the current time in UTC and measures waits.
type Clock interface {
	Now() time.Time
	// NewTimer returns a Timer that fires once, after d.
	NewTimer(d time.Duration) *Timer
}

// Timer is a single wait. Callers must Stop it when they no longer need it.
type Timer struct {
	C    <-chan time.Time
	stop func()
}

// Stop releases the timer. Stopping it again, or after it fired, does nothing.
func (t *Timer) Stop() {
	t.stop()
}

// System implements Clock using the operating system clock.
// It is the only place in the backend allowed to call time.Now directly.
type System struct{}

// Now returns the current UTC time.
func (System) Now() time.Time {
	return time.Now().UTC()
}

// NewTimer returns a Timer backed by the operating system.
func (System) NewTimer(d time.Duration) *Timer {
	t := time.NewTimer(d)
	return &Timer{C: t.C, stop: func() { t.Stop() }}
}

// Fake is a manually controlled, concurrency-safe Clock for tests.
type Fake struct {
	mu      sync.Mutex
	now     time.Time
	timers  map[*fakeTimer]struct{} // neither fired nor stopped
	changed chan struct{}           // closed and replaced when timers changes
}

type fakeTimer struct {
	at time.Time
	c  chan time.Time
}

// NewFake returns a Fake clock initialized to t in UTC.
func NewFake(t time.Time) *Fake {
	return &Fake{now: t.UTC(), timers: map[*fakeTimer]struct{}{}, changed: make(chan struct{})}
}

// Now returns the fake clock's current UTC time.
func (f *Fake) Now() time.Time {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.now
}

// Advance moves the fake clock forward (or backward) by d and fires the timers
// that became due.
func (f *Fake) Advance(d time.Duration) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.setLocked(f.now.Add(d))
}

// Set replaces the fake clock's current time with t in UTC and fires the timers
// that became due.
func (f *Fake) Set(t time.Time) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.setLocked(t.UTC())
}

func (f *Fake) setLocked(now time.Time) {
	f.now = now
	for t := range f.timers {
		if !now.Before(t.at) {
			t.c <- now // buffered, and a timer fires only once
			delete(f.timers, t)
			f.changedLocked()
		}
	}
}

// NewTimer returns a Timer that fires when the fake clock reaches its end.
func (f *Fake) NewTimer(d time.Duration) *Timer {
	f.mu.Lock()
	defer f.mu.Unlock()
	t := &fakeTimer{at: f.now.Add(d), c: make(chan time.Time, 1)}
	f.timers[t] = struct{}{}
	f.changedLocked()
	f.setLocked(f.now) // d may not be positive
	return &Timer{C: t.c, stop: func() {
		f.mu.Lock()
		defer f.mu.Unlock()
		if _, ok := f.timers[t]; ok {
			delete(f.timers, t)
			f.changedLocked()
		}
	}}
}

// AwaitTimers blocks until exactly n timers are waiting. Tests use it to know that
// other goroutines have reached their wait before they advance the clock.
func (f *Fake) AwaitTimers(ctx context.Context, n int) error {
	for {
		f.mu.Lock()
		waiting, changed := len(f.timers), f.changed
		f.mu.Unlock()
		if waiting == n {
			return nil
		}
		select {
		case <-changed:
		case <-ctx.Done():
			return fmt.Errorf("%d timers waiting, want %d: %w", waiting, n, ctx.Err())
		}
	}
}

func (f *Fake) changedLocked() {
	close(f.changed)
	f.changed = make(chan struct{})
}
