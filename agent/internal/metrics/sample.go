// Package metrics measures the server and sends the samples to the backend.
// The rules are in docs/moduller/telemetri.md.
package metrics

import (
	"context"
	"errors"
	"math"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

// A longer or shorter time between two readings means that the clock was set.
const (
	shortestGap = interval / 2
	longestGap  = 4 * interval
)

// Source reads the current values. The error covers every value that a sample
// cannot do without. The rest of the reading is valid even then.
type Source interface {
	Read(ctx context.Context) (Reading, error)
}

// Reading is what can be read at one moment. CPU and Network only grow, so a
// sample needs two readings.
type Reading struct {
	CPU     CPUTime // zero if unknown
	MemPct  float64
	DiskPct float64
	// Memory and Disk are nil if unknown.
	Memory, Disk *Amount
	// TempC is nil when the server has no temperature sensor.
	TempC *float64
	// Network holds the interfaces that count, by name. It is nil if unknown.
	Network map[string]Traffic
}

// CPUTime is the time since the start of the machine, over all processors.
type CPUTime struct {
	Busy, Total float64
}

// Traffic is the number of bytes since an interface was created.
type Traffic struct {
	Received, Sent uint64
}

// newSample combines two readings that were taken one after the other.
func newSample(last, current Reading, at time.Time, gap time.Duration) (api.Sample, error) {
	if gap < shortestGap || gap > longestGap {
		return api.Sample{}, errors.New("the clock was changed")
	}
	total := current.CPU.Total - last.CPU.Total
	if last.CPU.Total == 0 || total <= 0 {
		return api.Sample{}, errors.New("no earlier cpu reading to compare with")
	}
	if last.Network == nil {
		return api.Sample{}, errors.New("no earlier network reading to compare with")
	}

	var received, sent uint64
	for name, now := range current.Network {
		// An interface that has just appeared counts from the next reading on.
		if before, ok := last.Network[name]; ok {
			received += increase(before.Received, now.Received)
			sent += increase(before.Sent, now.Sent)
		}
	}
	return api.Sample{
		TS:       at,
		CPUPct:   percent((current.CPU.Busy - last.CPU.Busy) / total * 100),
		MemPct:   percent(current.MemPct),
		DiskPct:  percent(current.DiskPct),
		TempC:    current.TempC,
		NetRxBps: bitsPerSecond(received, gap),
		NetTxBps: bitsPerSecond(sent, gap),
	}, nil
}

// increase is 0 after a counter was reset: how much is missing is unknown.
func increase(before, now uint64) uint64 {
	if now < before {
		return 0
	}
	return now - before
}

func bitsPerSecond(bytes uint64, d time.Duration) int64 {
	return int64(math.Round(float64(bytes) * 8 / d.Seconds()))
}

// percent keeps rounding errors from leaving the range that the backend
// accepts.
func percent(v float64) float64 {
	return min(max(v, 0), 100)
}
