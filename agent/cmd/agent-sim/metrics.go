package main

import (
	"context"
	"log/slog"
	"math"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
)

const (
	// metricInterval is fixed by docs/03-mimari.md.
	metricInterval = 30 * time.Second
	// changingCPU is the value of options.cpu when --cpu is not used.
	changingCPU = -1
	// noBattery is the value of options.battery when --battery is not used.
	noBattery = -1
)

// sendMetrics returns a task that sends a made-up sample every 30 seconds. A
// sample that cannot be delivered is lost; only the real agent keeps them.
func sendMetrics(clk clock.Clock, logger *slog.Logger, cpu float64) session.Task {
	return func(ctx context.Context, backend *api.AgentClient) error {
		failing := false
		for {
			_, err := backend.SendMetrics(ctx, []api.Sample{sample(clk.Now(), cpu)})
			switch {
			case err == nil:
				failing = false
			case ctx.Err() != nil:
				return ctx.Err()
			case api.IsRevoked(err):
				return err
			case !failing:
				failing = true
				logger.Warn("metrics were not delivered", "error", err)
			}
			if err := clock.Sleep(ctx, clk, metricInterval); err != nil {
				return err
			}
		}
	}
}

// sample returns smooth curves that stay below the default alert rules. A CPU
// value set with --cpu is sent as it is: an alert needs every sample above its
// threshold.
func sample(now time.Time, cpu float64) api.Sample {
	wave := func(period time.Duration) float64 { // between -1 and 1
		return math.Sin(2 * math.Pi * float64(now.UnixNano()%int64(period)) / float64(period))
	}
	if cpu == changingCPU {
		cpu = round(34 + 8*wave(11*time.Minute) + 4*wave(3*time.Minute))
	}
	temperature := round(40 + 0.4*cpu)
	return api.Sample{
		TS:       now,
		CPUPct:   cpu,
		MemPct:   round(61 + 3*wave(17*time.Minute)),
		DiskPct:  72,
		TempC:    &temperature,
		NetRxBps: int64(400_000 + 250_000*wave(5*time.Minute)),
		NetTxBps: int64(150_000 + 90_000*wave(7*time.Minute)),
	}
}

// system returns what a heartbeat reports. The amounts fit to those of sample.
func system(now time.Time, battery float64) api.HostSystem {
	const gigabyte = 1 << 30
	s := api.HostSystem{
		PingMS:         new(40 + now.Unix()%7),
		MemTotalBytes:  new(int64(16 * gigabyte)),
		DiskUsedBytes:  new(int64(335 * gigabyte)),
		DiskTotalBytes: new(int64(466 * gigabyte)),
		RebootRequired: new(false),
	}
	s.MemUsedBytes = new(int64(sample(now, changingCPU).MemPct / 100 * 16 * gigabyte))
	if battery != noBattery {
		s.Power = &api.HostPower{OnBattery: true, BatteryPct: battery, BatteryHealthPct: new(73.0)}
	}
	return s
}

func round(v float64) float64 {
	return math.Round(v*10) / 10
}
