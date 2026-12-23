package clock

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"
)

func TestSystemReturnsUTC(t *testing.T) {
	now := (System{}).Now()
	if now.Location() != time.UTC {
		t.Fatalf("location = %v, want UTC", now.Location())
	}
}

func TestFakeClock(t *testing.T) {
	start := time.Date(2026, 1, 31, 14, 0, 0, 0, time.FixedZone("TR", 3*3600))
	f := NewFake(start)

	if got := f.Now(); !got.Equal(start) || got.Location() != time.UTC {
		t.Fatalf("initial Now = %v (%v), want UTC equivalent of %v", got, got.Location(), start)
	}

	f.Advance(90 * time.Second)
	if got, want := f.Now(), start.UTC().Add(90*time.Second); !got.Equal(want) {
		t.Fatalf("after Advance Now = %v, want %v", got, want)
	}

	next := start.Add(24 * time.Hour)
	f.Set(next)
	if got := f.Now(); !got.Equal(next) || got.Location() != time.UTC {
		t.Fatalf("after Set Now = %v (%v), want UTC equivalent of %v", got, got.Location(), next)
	}
}

func TestFakeClockConcurrent(t *testing.T) {
	f := NewFake(time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC))
	var wg sync.WaitGroup
	for range 16 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for range 50 {
				f.Advance(time.Second)
				_ = f.Now()
			}
		}()
	}
	wg.Wait()
	want := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC).Add(16 * 50 * time.Second)
	if got := f.Now(); !got.Equal(want) {
		t.Fatalf("final Now = %v, want %v", got, want)
	}
}

func TestSystemTimer(t *testing.T) {
	timer := (System{}).NewTimer(0)
	defer timer.Stop()
	select {
	case <-timer.C:
	case <-time.After(20 * time.Second):
		t.Fatal("timer did not fire")
	}
}

func TestFakeTimers(t *testing.T) {
	f := NewFake(time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC))
	short, long, stopped := f.NewTimer(time.Second), f.NewTimer(time.Minute), f.NewTimer(time.Second)
	stopped.Stop()
	fired := func(timer *Timer) bool {
		select {
		case <-timer.C:
			return true
		default:
			return false
		}
	}

	f.Advance(time.Second - 1)
	if fired(short) {
		t.Error("timer fired early")
	}
	f.Advance(1)
	if !fired(short) || fired(long) || fired(stopped) {
		t.Error("only the due timer must fire")
	}
	f.Set(f.Now().Add(time.Hour))
	if !fired(long) || fired(short) {
		t.Error("a due timer must fire exactly once")
	}
	if now := f.NewTimer(0); !fired(now) {
		t.Error("a timer without a wait must fire at once")
	}
	short.Stop()
	if err := f.AwaitTimers(t.Context(), 0); err != nil {
		t.Error(err)
	}
}

func TestFakeAwaitTimers(t *testing.T) {
	f := NewFake(time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC))
	go f.NewTimer(time.Second)
	go f.NewTimer(time.Second)
	if err := f.AwaitTimers(t.Context(), 2); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	if err := f.AwaitTimers(ctx, 3); !errors.Is(err, context.Canceled) {
		t.Errorf("err = %v, want canceled", err)
	}
}
