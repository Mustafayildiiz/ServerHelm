package service

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const day = 24 * time.Hour

// Cleanup removes data whose retention time is over.
type Cleanup struct {
	store     *repository.Store
	clk       clock.Clock
	batchSize int32
}

// NewCleanup returns a Cleanup that changes at most batchSize rows at once.
func NewCleanup(store *repository.Store, clk clock.Clock, batchSize int32) (*Cleanup, error) {
	if batchSize <= 0 {
		return nil, errors.New("cleanup batch size must be positive")
	}
	return &Cleanup{store: store, clk: clk, batchSize: batchSize}, nil
}

// Run applies the retention times of docs/04-veritabani.md. A failure in one kind of
// data does not keep the others from being cleaned.
func (c *Cleanup) Run(ctx context.Context) error {
	now := c.clk.Now()
	q := c.store.Queries
	var failed []error
	for _, data := range []struct {
		name string
		keep time.Duration
		// clean handles at most maxRows rows whose time ended at until or before.
		clean func(ctx context.Context, until time.Time, maxRows int32) (int64, error)
	}{
		{"metric samples", 7 * day, inBatches(q.DeleteOldMetricSamples)},
		{"metric rollups", 365 * day, inBatches(q.DeleteOldMetricRollups)},
		{"server status events", 365 * day, inBatches(q.DeleteOldServerStatusEvents)},
		{"command output", day, inBatches(q.ClearOldCommandOutput)},
		{"user tokens", 7 * day, inBatches(q.DeleteOldUserTokens)},
		{"refresh tokens", 7 * day, inBatches(q.DeleteOldRefreshTokens)},
		{"unpaired agents", time.Hour, inBatches(q.DeleteUnpairedAgents)},
		{"notifications", 90 * day, inBatches(q.DeleteOldNotifications)},
		{"audit log addresses", 90 * day, inBatches(q.ClearOldAuditIPs)},
		{"audit logs", 365 * day, inBatches(q.DeleteOldAuditLogs)},
	} {
		for more := true; more; {
			n, err := data.clean(ctx, now.Add(-data.keep), c.batchSize)
			if err != nil {
				failed = append(failed, fmt.Errorf("clean up %s: %w", data.name, err))
			}
			more = n == int64(c.batchSize)
		}
	}
	return errors.Join(failed...)
}

// inBatches gives the generated cleanup queries, which differ only in the name of their
// parameter type, one signature.
func inBatches[P ~struct {
	Until   time.Time
	MaxRows int32
}](query func(context.Context, P) (int64, error)) func(context.Context, time.Time, int32) (int64, error) {
	return func(ctx context.Context, until time.Time, maxRows int32) (int64, error) {
		return query(ctx, P{Until: until, MaxRows: maxRows})
	}
}
