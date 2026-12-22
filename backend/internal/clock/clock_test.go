package clock

import (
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
