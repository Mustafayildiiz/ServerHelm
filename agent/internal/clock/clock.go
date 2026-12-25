// Package clock abstracts time so that tests can advance it without sleeping.
package clock

import (
	"context"
	"sync"
	"time"
)

// Clock tells the time and creates timers. Every wait in the agent goes
// through it; only request timeouts use real time.
type Clock interface {
	// Now returns the current time in UTC.
	Now() time.Time
	// NewTimer returns a timer that fires once after d.
	NewTimer(d time.Duration) *Timer
}

// Timer fires once on C. Stop releases a timer that is no longer needed.
type Timer struct {
	C    <-chan time.Time
	stop func() bool
}

// Stop prevents the timer from firing. It reports whether the timer was still
// pending.
func (t *Timer) Stop() bool {
	return t.stop()
}

// Sleep waits for d or until ctx is done, in which case it returns ctx.Err().
func Sleep(ctx context.Context, clk Clock, d time.Duration) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	timer := clk.NewTimer(d)
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-timer.C:
		return nil
	}
}

// System implements Clock using the operating system clock. It is the only
// place in the agent allowed to call time.Now directly.
type System struct{}

// Now returns the current UTC time.
func (System) Now() time.Time {
	return time.Now().UTC()
}

// NewTimer returns a real timer.
func (System) NewTimer(d time.Duration) *Timer {
	t := time.NewTimer(d)
	return &Timer{C: t.C, stop: t.Stop}
}

// Fake is a manually advanced, concurrency-safe Clock for tests.
type Fake struct {
	mu      sync.Mutex
	now     time.Time
	pending map[*fakeTimer]struct{}
	changed chan struct{}
}

type fakeTimer struct {
	due time.Time
	c   chan time.Time
}

// NewFake returns a Fake clock initialized to t in UTC.
func NewFake(t time.Time) *Fake {
	return &Fake{
		now:     t.UTC(),
		pending: make(map[*fakeTimer]struct{}),
		changed: make(chan struct{}),
	}
}

// Now returns the fake clock's current UTC time.
func (f *Fake) Now() time.Time {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.now
}

// NewTimer returns a timer that fires when the clock is advanced by d.
func (f *Fake) NewTimer(d time.Duration) *Timer {
	f.mu.Lock()
	defer f.mu.Unlock()

	t := &fakeTimer{due: f.now.Add(d), c: make(chan time.Time, 1)}
	if d <= 0 {
		t.c <- f.now
	} else {
		f.pending[t] = struct{}{}
		f.notify()
	}
	return &Timer{C: t.c, stop: func() bool { return f.remove(t) }}
}

func (f *Fake) remove(t *fakeTimer) bool {
	f.mu.Lock()
	defer f.mu.Unlock()
	if _, ok := f.pending[t]; !ok {
		return false
	}
	delete(f.pending, t)
	f.notify()
	return true
}

// notify wakes BlockUntil callers. f.mu must be held.
func (f *Fake) notify() {
	close(f.changed)
	f.changed = make(chan struct{})
}

// Advance moves the clock forward by d and fires every timer that becomes due.
// Fired timers are no longer pending when Advance returns.
func (f *Fake) Advance(d time.Duration) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.now = f.now.Add(d)
	for t := range f.pending {
		if !t.due.After(f.now) {
			delete(f.pending, t)
			t.c <- f.now
		}
	}
	f.notify()
}

// Set changes the time without any time passing, like NTP does. Pending timers
// keep the duration that is left.
func (f *Fake) Set(now time.Time) {
	f.mu.Lock()
	defer f.mu.Unlock()
	jump := now.Sub(f.now)
	f.now = now.UTC()
	for t := range f.pending {
		t.due = t.due.Add(jump)
	}
}

// BlockUntil waits until exactly n timers are pending, which means that every
// loop driven by this clock has finished its work and waits again.
func (f *Fake) BlockUntil(ctx context.Context, n int) error {
	for {
		f.mu.Lock()
		count, changed := len(f.pending), f.changed
		f.mu.Unlock()
		if count == n {
			return nil
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-changed:
		}
	}
}
