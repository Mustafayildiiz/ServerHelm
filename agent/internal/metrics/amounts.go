package metrics

import (
	"context"
	"math"
	"sync"
)

// Amount is how much of something is used.
type Amount struct {
	Used, Total int64
}

// newAmount returns nil for numbers that cannot be right.
func newAmount(used, total uint64) *Amount {
	if total == 0 || used > total || total > math.MaxInt64 {
		return nil
	}
	return &Amount{Used: int64(used), Total: int64(total)}
}

// Recorder is a Source that remembers the last amounts. A heartbeat reports
// them without reading the disk itself, which can hang.
type Recorder struct {
	Source

	mu     sync.Mutex
	memory *Amount
	disk   *Amount
}

// Read implements Source.
func (r *Recorder) Read(ctx context.Context) (Reading, error) {
	reading, err := r.Source.Read(ctx)
	r.mu.Lock()
	defer r.mu.Unlock()
	r.memory, r.disk = reading.Memory, reading.Disk
	return reading, err
}

// Amounts returns the memory and the disk of the last reading, nil if unknown.
func (r *Recorder) Amounts() (memory, disk *Amount) {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.memory, r.disk
}
