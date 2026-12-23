package api

import (
	"math/rand/v2"
	"time"
)

const (
	shortestDelay = time.Second
	longestDelay  = 60 * time.Second
)

// Backoff produces growing, randomized delays between 1 and 60 seconds for
// retrying failed requests. The zero value is ready to use. It is not safe for
// concurrent use.
type Backoff struct {
	// Rand returns a number in [0, 1); nil means math/rand/v2.
	Rand func() float64

	ceiling time.Duration
}

// Next returns the delay before the next attempt.
func (b *Backoff) Next() time.Duration {
	b.ceiling = min(max(b.ceiling*2, 2*shortestDelay), longestDelay)
	floor := max(b.ceiling/2, shortestDelay)

	random := rand.Float64
	if b.Rand != nil {
		random = b.Rand
	}
	return floor + time.Duration(random()*float64(b.ceiling-floor))
}

// Reset starts over after a successful attempt.
func (b *Backoff) Reset() {
	b.ceiling = 0
}
