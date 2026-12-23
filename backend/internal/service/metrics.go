package service

import (
	"context"
	"errors"
	"fmt"
	"math"
	"slices"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	// maxSampleAge is how late a sample may arrive. Agents buffer as much.
	maxSampleAge = time.Hour
	// maxSampleLead is how far the clock of an agent may be ahead.
	maxSampleLead = 60 * time.Second
	// rollupWindow is how far back the hourly rows are computed again. It has to be
	// longer than maxSampleAge, so that late samples are included.
	rollupWindow = 3 * time.Hour
)

// Metrics implements the measurements of servers: storing, summarizing and charting.
type Metrics struct {
	store *repository.Store
	clk   clock.Clock
	auth  *authz.Authorizer
}

// NewMetrics returns a Metrics service.
func NewMetrics(store *repository.Store, clk clock.Clock) *Metrics {
	return &Metrics{store: store, clk: clk, auth: authz.New(store)}
}

// Sample is one measurement as an agent reports it. A value is nil when the agent did
// not send it, which is only allowed for TempC.
type Sample struct {
	TS       time.Time
	CPUPct   *float64
	MemPct   *float64
	DiskPct  *float64
	TempC    *float64
	NetRxBps *int64
	NetTxBps *int64
}

func (s Sample) valid() bool {
	for _, pct := range []*float64{s.CPUPct, s.MemPct, s.DiskPct} {
		if pct == nil || *pct < 0 || *pct > 100 {
			return false
		}
	}
	for _, bps := range []*int64{s.NetRxBps, s.NetTxBps} {
		if bps == nil || *bps < 0 {
			return false
		}
	}
	// An infinite value could be stored, but not be sent to a client.
	return s.TempC == nil || math.Abs(*s.TempC) <= math.MaxFloat32
}

// Ingest stores the samples of an agent and returns how many it dropped because they
// are invalid or too old. A sample that is already stored is not dropped, so a repeated
// request gets the same answer.
func (m *Metrics) Ingest(ctx context.Context, agent AgentPrincipal, samples []Sample) (dropped int, err error) {
	err = m.store.InTx(ctx, func(q *repository.Queries) error {
		// Storing a sample waits for this lock anyway, because of the foreign key.
		if _, err := lockAgentServer(ctx, q, agent); err != nil {
			return err
		}
		now := m.clk.Now()
		// Newest first: samples that are too far ahead all get the same time, and the
		// first one stored stays.
		for _, sample := range slices.Backward(samples) {
			if !sample.valid() || sample.TS.Before(now.Add(-maxSampleAge)) {
				dropped++
				continue
			}
			if sample.TS.After(now.Add(maxSampleLead)) {
				sample.TS = now
			}
			params := repository.CreateMetricSampleParams{
				ServerID:   agent.ServerID,
				Ts:         sample.TS,
				ReceivedAt: now,
				CpuPct:     float32(*sample.CPUPct),
				MemPct:     float32(*sample.MemPct),
				DiskPct:    float32(*sample.DiskPct),
				NetRxBps:   *sample.NetRxBps,
				NetTxBps:   *sample.NetTxBps,
			}
			if sample.TempC != nil {
				params.TempC = pgtype.Float4{Float32: float32(*sample.TempC), Valid: true}
			}
			if err := q.CreateMetricSample(ctx, params); err != nil {
				return fmt.Errorf("store sample: %w", err)
			}
		}
		return nil
	})
	return dropped, err
}

// RollUp computes the hourly rows of the last hours again, which adds samples that
// arrived late.
func (m *Metrics) RollUp(ctx context.Context) error {
	since := m.clk.Now().Add(-rollupWindow).Truncate(time.Hour)
	servers, err := m.store.ListServersWithSamplesSince(ctx, since)
	if err != nil {
		return fmt.Errorf("look for samples: %w", err)
	}
	// One transaction per server, which locks the server first. The other order could
	// deadlock with its deletion.
	var failed []error
	for _, serverID := range servers {
		err := m.store.InTx(ctx, func(q *repository.Queries) error {
			if _, err := lockServer(ctx, q, serverID); err != nil {
				return err
			}
			return q.RollUpMetrics(ctx, repository.RollUpMetricsParams{ServerID: serverID, Since: since})
		})
		if err != nil && !errors.Is(err, apperr.ErrNotFound) { // deleted meanwhile
			failed = append(failed, fmt.Errorf("roll up metrics: %w", err))
		}
	}
	return errors.Join(failed...)
}

// ChartRange is the period a chart covers, up to now.
type ChartRange string

// Chart ranges from docs/11-api-sozlesmesi.md.
const (
	RangeHour ChartRange = "1h"
	RangeDay  ChartRange = "24h"
	RangeWeek ChartRange = "7d"
)

// Valid reports whether r is a known value.
func (r ChartRange) Valid() bool {
	switch r {
	case RangeHour, RangeDay, RangeWeek:
		return true
	default:
		return false
	}
}

// size returns the length of the range and of the buckets it is divided into.
func (r ChartRange) size() (length, bucket time.Duration) {
	switch r {
	case RangeHour:
		return time.Hour, 30 * time.Second
	case RangeDay:
		return 24 * time.Hour, 5 * time.Minute
	default:
		return 7 * 24 * time.Hour, time.Hour
	}
}

// Chart is the data of a chart. Buckets without samples have no point.
type Chart struct {
	Bucket time.Duration
	Points []repository.ListMetricPointsRow
}

// Chart returns the metrics of a server. The first bucket is the one in which the range
// starts, the last one is not over yet.
func (m *Metrics) Chart(ctx context.Context, userID, serverID uuid.UUID, r ChartRange) (Chart, error) {
	if err := m.auth.Can(ctx, userID, serverID, authz.ServerView, nil); err != nil {
		return Chart{}, err
	}
	now := m.clk.Now()
	length, bucket := r.size()
	from := now.Add(-length).Truncate(bucket)
	samplesFrom := from
	if r == RangeWeek { // the hourly rows, but the one of this hour may be out of date
		samplesFrom = now.Truncate(bucket)
	}
	points, err := m.store.ListMetricPoints(ctx, repository.ListMetricPointsParams{
		ServerID: serverID, RollupsFrom: from, SamplesFrom: samplesFrom, BucketSeconds: int32(bucket / time.Second),
	})
	if err != nil {
		return Chart{}, fmt.Errorf("load metrics: %w", err)
	}
	return Chart{Bucket: bucket, Points: points}, nil
}
