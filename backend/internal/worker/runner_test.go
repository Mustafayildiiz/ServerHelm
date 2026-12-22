package worker

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func TestRunnerRunsAndShutsDownGracefully(t *testing.T) {
	var count atomic.Int32
	done := make(chan struct{})

	r := NewRunner(slog.New(slog.NewJSONHandler(&bytes.Buffer{}, nil)))
	r.Register(Job{
		Name:     "counter",
		Interval: 10 * time.Millisecond,
		Run: func(context.Context) error {
			if count.Add(1) == 3 {
				close(done)
			}
			return nil
		},
	})

	ctx, cancel := context.WithCancel(context.Background())
	stopped := make(chan struct{})
	go func() {
		r.Run(ctx)
		close(stopped)
	}()

	select {
	case <-done:
	case <-time.After(2 * time.Second):
		t.Fatal("job did not reach 3 executions in time")
	}
	cancel()

	select {
	case <-stopped:
	case <-time.After(2 * time.Second):
		t.Fatal("runner did not stop after context cancel")
	}
}

func TestRunnerRecoversPanicAndContinues(t *testing.T) {
	var logBuf bytes.Buffer
	var runs atomic.Int32
	recovered := make(chan struct{})

	r := NewRunner(slog.New(slog.NewJSONHandler(&logBuf, nil)))
	r.Register(Job{
		Name:     "flaky",
		Interval: 10 * time.Millisecond,
		Run: func(context.Context) error {
			n := runs.Add(1)
			if n == 1 {
				panic("boom")
			}
			if n == 2 {
				close(recovered)
				return errors.New("transient")
			}
			return nil
		},
	})

	ctx, cancel := context.WithCancel(context.Background())
	stopped := make(chan struct{})
	go func() {
		r.Run(ctx)
		close(stopped)
	}()

	select {
	case <-recovered:
	case <-time.After(2 * time.Second):
		t.Fatal("runner did not recover and continue after panic")
	}
	cancel()
	<-stopped

	if !strings.Contains(logBuf.String(), `"background job panicked"`) {
		t.Errorf("expected panic log, got %s", logBuf.String())
	}
}

func TestRunnerInitialDelayCanceled(t *testing.T) {
	var called atomic.Bool
	r := NewRunner(slog.New(slog.NewJSONHandler(&bytes.Buffer{}, nil)))
	r.Register(Job{
		Name:         "delayed",
		Interval:     10 * time.Millisecond,
		InitialDelay: 5 * time.Second,
		Run: func(context.Context) error {
			called.Store(true)
			return nil
		},
	})

	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	r.Run(ctx)

	if called.Load() {
		t.Fatal("delayed job should not run when context is canceled during InitialDelay")
	}
}
