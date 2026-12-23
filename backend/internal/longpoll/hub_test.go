package longpoll

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

// poll starts a Poll in the background. The number of checks is read after it ended.
type poll struct {
	checks int
	ended  chan error
}

func start(ctx context.Context, h *Hub, key uuid.UUID, check func(n int) (bool, error)) *poll {
	p := &poll{ended: make(chan error, 1)}
	go func() {
		p.ended <- h.Poll(ctx, key, MaxWait, func(context.Context) (bool, error) {
			p.checks++
			return check(p.checks)
		})
	}()
	return p
}

func noNews(int) (bool, error) { return false, nil }

func (p *poll) wantEnd(t *testing.T, checks int, want error) {
	t.Helper()
	select {
	case err := <-p.ended:
		if !errors.Is(err, want) || p.checks != checks {
			t.Fatalf("Poll = %v after %d checks, want %v after %d", err, p.checks, want, checks)
		}
	case <-time.After(20 * time.Second):
		t.Fatal("Poll did not return")
	}
}

func awaitTimers(t *testing.T, clk *clock.Fake, n int) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	if err := clk.AwaitTimers(ctx, n); err != nil {
		t.Fatal(err)
	}
}

func newHub(t *testing.T) (*Hub, *clock.Fake) {
	t.Helper()
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	h := NewHub(clk)
	t.Cleanup(func() {
		if len(h.waiters) != 0 {
			t.Errorf("%d keys left behind", len(h.waiters))
		}
		awaitTimers(t, clk, 0)
	})
	return h, clk
}

func TestPollReturnsNewsAtOnce(t *testing.T) {
	h, _ := newHub(t)
	start(t.Context(), h, uuid.New(), func(int) (bool, error) { return true, nil }).wantEnd(t, 1, nil)
	failure := errors.New("database down")
	start(t.Context(), h, uuid.New(), func(int) (bool, error) { return false, failure }).wantEnd(t, 1, failure)
}

func TestWakeReachesOnlyItsKey(t *testing.T) {
	h, clk := newHub(t)
	key, other := uuid.New(), uuid.New()
	onSecond := func(n int) (bool, error) { return n == 2, nil }
	first, second := start(t.Context(), h, key, onSecond), start(t.Context(), h, key, onSecond)
	bystander := start(t.Context(), h, other, noNews)
	awaitTimers(t, clk, 3)

	h.Wake(key)
	first.wantEnd(t, 2, nil)
	second.wantEnd(t, 2, nil)
	h.Wake(key) // nobody waits any more

	clk.Advance(MaxWait)
	bystander.wantEnd(t, 2, nil) // at once and when its time was over
}

// News that arrives while the first check is still reading must not wait for the timeout.
func TestWakeDuringCheckIsNotLost(t *testing.T) {
	h, _ := newHub(t)
	key := uuid.New()
	start(t.Context(), h, key, func(n int) (bool, error) {
		if n == 1 {
			h.Wake(key)
			h.Wake(key) // never blocks
		}
		return n == 2, nil
	}).wantEnd(t, 2, nil)
}

func TestPollEndsWithoutNews(t *testing.T) {
	h, clk := newHub(t)
	key := uuid.New()
	if err := h.Poll(t.Context(), key, 0, func(context.Context) (bool, error) { return false, nil }); err != nil {
		t.Fatal(err)
	}

	ctx, hangUp := context.WithCancel(t.Context())
	gone := start(ctx, h, key, noNews)
	stays := start(t.Context(), h, key, noNews)
	awaitTimers(t, clk, 2)
	hangUp()
	gone.wantEnd(t, 1, nil)

	h.Close()
	h.Close()
	stays.wantEnd(t, 1, nil)
	start(t.Context(), h, key, noNews).wantEnd(t, 1, nil)
}

func TestHubConcurrently(t *testing.T) {
	h, _ := newHub(t)
	keys := []uuid.UUID{uuid.New(), uuid.New()}
	var wg sync.WaitGroup
	for i := range 32 {
		key := keys[i%len(keys)]
		wg.Go(func() {
			var mu sync.Mutex
			news := false
			go func() {
				mu.Lock()
				news = true
				mu.Unlock()
				h.Wake(key)
			}()
			err := h.Poll(context.Background(), key, MaxWait, func(context.Context) (bool, error) {
				mu.Lock()
				defer mu.Unlock()
				return news, nil
			})
			if err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()
}
