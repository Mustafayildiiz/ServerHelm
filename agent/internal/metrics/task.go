package metrics

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"slices"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/buffer"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
)

const (
	// interval is fixed by docs/03-mimari.md.
	interval = 30 * time.Second
	// bufferSize is one hour of samples. The backend drops older ones.
	bufferSize = 120
)

const (
	deliveryProblem = "metrics were not delivered, retrying"
	refusalProblem  = "metrics were refused and are dropped"
)

// Run returns a task that takes a sample every 30 seconds and sends it. Samples
// that cannot be delivered are kept, up to an hour, and sent later. They belong
// to the session: another token can stand for another server.
func Run(source Source, clk clock.Clock, logger *slog.Logger) session.Task {
	return func(ctx context.Context, backend *api.AgentClient) error {
		r := reporter{
			source: source, clock: clk, logger: logger, backend: backend,
			waiting: buffer.New[api.Sample](bufferSize),
		}
		return r.run(ctx)
	}
}

type reporter struct {
	source  Source
	clock   clock.Clock
	logger  *slog.Logger
	backend *api.AgentClient
	waiting *buffer.Buffer[api.Sample]

	last   Reading
	lastAt time.Time

	backoff  api.Backoff
	failedAt time.Time
	delay    time.Duration // after failedAt, 0 when nothing failed

	// What was logged already.
	unreadable bool
	delivered  bool
	outdated   bool
	problem    string
}

func (r *reporter) run(ctx context.Context) error {
	r.measure(ctx)
	for {
		wait := r.left(r.lastAt, interval)
		if r.delay > 0 {
			wait = min(wait, r.left(r.failedAt, r.delay))
		}
		if err := clock.Sleep(ctx, r.clock, wait); err != nil {
			return err
		}
		// Samples are also taken between two attempts, but do not cause one.
		if r.left(r.lastAt, interval) == 0 {
			r.measure(ctx)
		}
		if r.delay > 0 && r.left(r.failedAt, r.delay) > 0 {
			continue
		}
		if err := r.deliver(ctx); err != nil {
			return err
		}
	}
}

// left returns how much of d is left if it started at start. It is 0 when the
// clock was set back, which could otherwise mean hours of waiting.
func (r *reporter) left(start time.Time, d time.Duration) time.Duration {
	passed := r.clock.Now().Sub(start)
	if passed < 0 {
		return 0
	}
	return max(d-passed, 0)
}

// measure adds a sample to the waiting ones. The first call has nothing to
// compare with and only prepares the next one.
func (r *reporter) measure(ctx context.Context) {
	last, lastAt := r.last, r.lastAt
	r.lastAt = r.clock.Now()
	var err error
	r.last, err = r.source.Read(ctx)
	if err == nil && !lastAt.IsZero() {
		var sample api.Sample
		sample, err = newSample(last, r.last, r.lastAt, r.lastAt.Sub(lastAt))
		if err == nil {
			r.waiting.Push(sample)
		}
	}
	// The API allows no gaps except for the temperature, and a made-up value
	// could hide a problem or cause an alert.
	if err != nil && !r.unreadable && ctx.Err() == nil {
		r.logger.Warn("metrics cannot be read, no sample is taken", "error", err)
	}
	r.unreadable = err != nil
}

// deliver sends the waiting samples, oldest first. The error is not nil if the
// session has ended.
func (r *reporter) deliver(ctx context.Context) error {
	r.delay = 0
	for r.waiting.Len() > 0 {
		batch := r.waiting.Oldest(api.MaxSamplesPerRequest)
		resp, err := r.backend.SendMetrics(ctx, batch)
		switch {
		case err == nil:
			r.waiting.Remove(len(batch))
			r.backoff.Reset()
			r.logDelivery(len(batch), resp)
		case ctx.Err() != nil:
			return ctx.Err()
		case api.IsRevoked(err):
			return err
		case isRefused(err):
			// Sending them again would only block the following ones.
			r.waiting.Remove(len(batch))
			r.logProblem(refusalProblem, err, len(batch))
		default:
			// Some of them may have arrived. Sending those again is harmless:
			// the backend recognizes them by their time.
			r.failedAt, r.delay = r.clock.Now(), r.backoff.Next()
			r.logProblem(deliveryProblem, err, len(batch))
			return nil
		}
	}
	return nil
}

// isRefused reports whether the backend does not accept the request as it is.
// Other 4xx answers do not count, because a proxy in between can send them for
// a while.
func isRefused(err error) bool {
	var apiErr *api.Error
	return errors.As(err, &apiErr) && slices.Contains([]int{
		http.StatusBadRequest, http.StatusRequestEntityTooLarge, http.StatusUnprocessableEntity,
	}, apiErr.Status)
}

func (r *reporter) logDelivery(samples int, resp api.MetricsResponse) {
	if !r.delivered {
		r.logger.Info("metrics delivered", "samples", samples)
	}
	r.delivered, r.problem = true, ""

	outdated := resp.Dropped > 0
	if outdated && !r.outdated {
		r.logger.Warn("backend dropped samples, they are older than an hour or the clock of this machine is wrong",
			"samples", samples, "dropped", resp.Dropped)
	}
	r.outdated = outdated
}

func (r *reporter) logProblem(problem string, err error, samples int) {
	if problem != r.problem {
		r.logger.Warn(problem, "error", err, "samples", samples)
	}
	r.delivered, r.problem = false, problem
}
