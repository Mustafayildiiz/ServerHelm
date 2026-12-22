package worker

import (
	"context"
	"log/slog"
	"runtime/debug"
	"sync"
)

type queuedTask struct {
	name string
	run  func(ctx context.Context) error
}

// Queue runs one-off tasks in the background so requests need not wait for them.
// Tasks are held in memory only and are lost when the process is killed.
type Queue struct {
	logger *slog.Logger
	tasks  chan queuedTask
	ctx    context.Context
	cancel context.CancelFunc
	wg     sync.WaitGroup

	mu     sync.RWMutex
	closed bool
}

// NewQueue starts workers goroutines serving at most capacity waiting tasks.
func NewQueue(logger *slog.Logger, workers, capacity int) *Queue {
	if logger == nil {
		logger = slog.Default()
	}
	ctx, cancel := context.WithCancel(context.Background())
	q := &Queue{logger: logger, tasks: make(chan queuedTask, capacity), ctx: ctx, cancel: cancel}
	for range workers {
		q.wg.Add(1)
		go func() {
			defer q.wg.Done()
			for t := range q.tasks {
				q.exec(t)
			}
		}()
	}
	return q
}

// Submit schedules run without blocking. A task that does not fit is dropped and logged.
func (q *Queue) Submit(name string, run func(ctx context.Context) error) {
	q.mu.RLock()
	defer q.mu.RUnlock()
	if q.closed {
		q.logger.Error("background task dropped: queue closed", "task", name)
		return
	}
	select {
	case q.tasks <- queuedTask{name: name, run: run}:
	default:
		q.logger.Error("background task dropped: queue full", "task", name)
	}
}

// Close stops accepting tasks and waits for the accepted ones. When ctx ends
// first, running tasks are canceled.
func (q *Queue) Close(ctx context.Context) {
	q.mu.Lock()
	if !q.closed {
		q.closed = true
		close(q.tasks)
	}
	q.mu.Unlock()

	stop := context.AfterFunc(ctx, q.cancel)
	defer stop()
	q.wg.Wait()
	q.cancel()
}

func (q *Queue) exec(t queuedTask) {
	defer func() {
		if rec := recover(); rec != nil {
			q.logger.Error("background task panicked", "task", t.name, "panic", rec, "stack", string(debug.Stack()))
		}
	}()
	if err := t.run(q.ctx); err != nil {
		q.logger.Error("background task failed", "task", t.name, "error", err)
	}
}
