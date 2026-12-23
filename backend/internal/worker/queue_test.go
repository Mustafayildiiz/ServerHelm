package worker_test

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"sync/atomic"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/worker"
)

func discardLogger() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}

func TestQueueDrainsOnClose(t *testing.T) {
	q := worker.NewQueue(discardLogger(), 2, 10)
	var done atomic.Int32
	q.Submit("panic", func(context.Context) error { panic("boom") })
	q.Submit("error", func(context.Context) error { return errors.New("nope") })
	for range 5 {
		q.Submit("ok", func(context.Context) error { done.Add(1); return nil })
	}
	q.Close(context.Background())
	if done.Load() != 5 {
		t.Errorf("done = %d, want 5", done.Load())
	}
	q.Submit("late", func(context.Context) error { done.Add(1); return nil })
	q.Close(context.Background())
	if done.Load() != 5 {
		t.Error("task ran after Close")
	}
}

func TestQueueSubmitNeverBlocks(t *testing.T) {
	q := worker.NewQueue(discardLogger(), 1, 1)
	started, release := make(chan struct{}), make(chan struct{})
	var ran atomic.Int32
	q.Submit("busy", func(context.Context) error { close(started); <-release; return nil })
	<-started
	q.Submit("waiting", func(context.Context) error { ran.Add(1); return nil })
	q.Submit("dropped", func(context.Context) error { ran.Add(1); return nil })
	close(release)
	q.Close(context.Background())
	if ran.Load() != 1 {
		t.Errorf("ran = %d, want 1", ran.Load())
	}
}

func TestQueueCloseCancelsRunningTasks(t *testing.T) {
	q := worker.NewQueue(discardLogger(), 1, 1)
	started := make(chan struct{})
	var canceled atomic.Bool
	q.Submit("stuck", func(ctx context.Context) error {
		close(started)
		<-ctx.Done()
		canceled.Store(true)
		return ctx.Err()
	})
	<-started
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	q.Close(ctx)
	if !canceled.Load() {
		t.Error("running task was not canceled")
	}
}
