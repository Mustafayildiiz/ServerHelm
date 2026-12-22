// Package worker runs periodic background jobs with panic recovery and graceful shutdown.
package worker

import (
	"context"
	"log/slog"
	"runtime/debug"
	"sync"
	"time"
)

// Job describes a single recurring background task.
type Job struct {
	Name         string
	Interval     time.Duration
	InitialDelay time.Duration
	Run          func(ctx context.Context) error
}

// Runner coordinates a set of recurring background jobs.
type Runner struct {
	logger *slog.Logger
	jobs   []Job
}

// NewRunner returns a Runner that logs errors and panics with logger.
func NewRunner(logger *slog.Logger) *Runner {
	if logger == nil {
		logger = slog.Default()
	}
	return &Runner{logger: logger}
}

// Register adds job to the runner. Must be called before Run.
func (r *Runner) Register(job Job) {
	r.jobs = append(r.jobs, job)
}

// Run starts all registered jobs and blocks until ctx is canceled and every
// running job has returned.
func (r *Runner) Run(ctx context.Context) {
	var wg sync.WaitGroup
	for _, job := range r.jobs {
		if job.Run == nil || job.Interval <= 0 {
			r.logger.Warn("skipping invalid background job", "job", job.Name)
			continue
		}
		wg.Add(1)
		go func(j Job) {
			defer wg.Done()
			r.runJob(ctx, j)
		}(job)
	}
	wg.Wait()
}

func (r *Runner) runJob(ctx context.Context, job Job) {
	if job.InitialDelay > 0 {
		timer := time.NewTimer(job.InitialDelay)
		select {
		case <-ctx.Done():
			timer.Stop()
			return
		case <-timer.C:
		}
	}

	ticker := time.NewTicker(job.Interval)
	defer ticker.Stop()

	for {
		r.execSafely(ctx, job)
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
		}
	}
}

func (r *Runner) execSafely(ctx context.Context, job Job) {
	defer func() {
		if rec := recover(); rec != nil {
			r.logger.Error("background job panicked",
				"job", job.Name,
				"panic", rec,
				"stack", string(debug.Stack()),
			)
		}
	}()

	if err := job.Run(ctx); err != nil && ctx.Err() == nil {
		r.logger.Error("background job failed", "job", job.Name, "error", err)
	}
}
