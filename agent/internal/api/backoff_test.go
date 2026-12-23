package api_test

import (
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

func TestBackoffBounds(t *testing.T) {
	const almostOne = 0.999999
	seconds := func(values ...int) []time.Duration {
		var d []time.Duration
		for _, v := range values {
			d = append(d, time.Duration(v)*time.Second)
		}
		return d
	}
	tests := []struct {
		name   string
		random float64
		want   []time.Duration
	}{
		{"shortest", 0, seconds(1, 2, 4, 8, 16, 30, 30, 30)},
		{"longest", almostOne, seconds(2, 4, 8, 16, 32, 60, 60, 60)},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			b := api.Backoff{Rand: func() float64 { return tt.random }}
			for round := range 2 {
				for i, want := range tt.want {
					if got := b.Next().Round(time.Second); got != want {
						t.Errorf("round %d, attempt %d: %v, want %v", round, i, got, want)
					}
				}
				b.Reset()
			}
		})
	}
}

func TestBackoffIsRandomAndStaysInRange(t *testing.T) {
	seen := make(map[time.Duration]bool)
	for range 100 {
		var b api.Backoff
		for range 100 {
			d := b.Next()
			if d < time.Second || d > time.Minute {
				t.Fatalf("delay %v is outside 1-60 s", d)
			}
			seen[d] = true
		}
	}
	if len(seen) < 100 {
		t.Errorf("only %d different delays", len(seen))
	}
}
