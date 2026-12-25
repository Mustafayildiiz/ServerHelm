package clock

import (
	"context"
	"errors"
	"testing"
	"time"
)

var start = time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)

func testContext(t *testing.T) context.Context {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	t.Cleanup(cancel)
	return ctx
}

func TestSystemNowIsUTC(t *testing.T) {
	if loc := (System{}).Now().Location(); loc != time.UTC {
		t.Errorf("location = %v, want UTC", loc)
	}
}

func TestSystemTimerFiresAndStops(t *testing.T) {
	timer := System{}.NewTimer(time.Nanosecond)
	<-timer.C
	if timer.Stop() {
		t.Error("Stop reported a fired timer as pending")
	}
	if !(System{}).NewTimer(time.Hour).Stop() {
		t.Error("Stop reported a pending timer as fired")
	}
}

func TestFakeFiresDueTimersOnly(t *testing.T) {
	clk := NewFake(start)
	early, late := clk.NewTimer(time.Second), clk.NewTimer(time.Minute)

	clk.Advance(time.Second)
	select {
	case at := <-early.C:
		if want := start.Add(time.Second); !at.Equal(want) {
			t.Errorf("fired at %v, want %v", at, want)
		}
	default:
		t.Error("due timer did not fire")
	}
	select {
	case <-late.C:
		t.Error("timer fired too early")
	default:
	}
	if err := clk.BlockUntil(testContext(t), 1); err != nil {
		t.Errorf("one timer should still be pending: %v", err)
	}
}

func TestFakeSetKeepsWhatIsLeft(t *testing.T) {
	clk := NewFake(start)
	timer := clk.NewTimer(time.Minute)
	clk.Advance(50 * time.Second)
	clk.Set(start.Add(-3 * time.Hour))
	if got, want := clk.Now(), start.Add(-3*time.Hour); !got.Equal(want) {
		t.Errorf("Now = %v, want %v", got, want)
	}
	clk.Advance(9 * time.Second)
	if len(timer.C) != 0 {
		t.Error("the timer fired too early")
	}
	clk.Advance(time.Second)
	if len(timer.C) != 1 {
		t.Error("the timer did not fire")
	}
}

func TestSleep(t *testing.T) {
	clk := NewFake(start)
	ctx := testContext(t)

	done := make(chan error, 1)
	go func() { done <- Sleep(ctx, clk, time.Minute) }()
	if err := clk.BlockUntil(ctx, 1); err != nil {
		t.Fatal(err)
	}
	clk.Advance(time.Minute)
	if err := <-done; err != nil {
		t.Errorf("Sleep = %v, want nil", err)
	}
}

func TestSleepCanceledReleasesTimer(t *testing.T) {
	clk := NewFake(start)
	ctx := testContext(t)

	sleepCtx, cancel := context.WithCancel(ctx)
	done := make(chan error, 1)
	go func() { done <- Sleep(sleepCtx, clk, time.Minute) }()
	if err := clk.BlockUntil(ctx, 1); err != nil {
		t.Fatal(err)
	}
	cancel()
	if err := <-done; !errors.Is(err, context.Canceled) {
		t.Errorf("Sleep = %v, want context.Canceled", err)
	}
	if err := clk.BlockUntil(ctx, 0); err != nil {
		t.Errorf("canceled sleep left a pending timer: %v", err)
	}
}
