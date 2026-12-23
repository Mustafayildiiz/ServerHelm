package clock

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestServerCorrectsTheLocalClock(t *testing.T) {
	serverStart := time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)
	for _, skew := range []time.Duration{0, 3 * time.Hour, -3 * time.Hour} {
		local := NewFake(serverStart.Add(skew))
		server := NewServer(local)

		sentAt := local.Now()
		local.Advance(2 * time.Second) // the request took this long
		server.Sync(sentAt, serverStart.Add(time.Second))
		if err := server.Wait(context.Background()); err != nil {
			t.Fatal(err)
		}
		// The backend is at least one and at most two seconds after its start.
		if got, want := server.Now(), serverStart.Add(3*time.Second); !got.Equal(want) {
			t.Errorf("skew %s: now = %s, want %s", skew, got, want)
		}
		local.Advance(time.Minute)
		if got, want := server.Now(), serverStart.Add(63*time.Second); !got.Equal(want) {
			t.Errorf("skew %s: a minute later = %s, want %s", skew, got, want)
		}

		// Somebody corrects the local clock; the next answer follows it.
		local.Advance(time.Hour)
		server.Sync(local.Now(), serverStart.Add(2*time.Minute))
		if got, want := server.Now(), serverStart.Add(2*time.Minute); !got.Equal(want) {
			t.Errorf("skew %s: after the second answer = %s, want %s", skew, got, want)
		}
	}
}

func TestServerWaitsForTheFirstAnswer(t *testing.T) {
	local := NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC))
	server := NewServer(local)
	server.Sync(local.Now(), time.Time{}) // an answer without the time

	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := server.Wait(ctx); !errors.Is(err, context.Canceled) {
		t.Errorf("wait returned %v before the time was known", err)
	}
	if !server.Now().Equal(local.Now()) {
		t.Errorf("now = %s without an answer", server.Now())
	}
}
