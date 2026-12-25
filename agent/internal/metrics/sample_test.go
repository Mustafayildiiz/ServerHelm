package metrics

import (
	"math"
	"testing"
	"time"

	"github.com/shirou/gopsutil/v4/sensors"
)

var start = time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)

func TestNewSample(t *testing.T) {
	temperature := 54.5
	last := Reading{
		CPU:     CPUTime{Busy: 1000, Total: 5000},
		Network: map[string]Traffic{"eth0": {Received: 1_000_000, Sent: 500_000}, "wlan0": {Received: 100, Sent: 100}},
	}
	current := Reading{
		CPU: CPUTime{Busy: 1030, Total: 5120}, MemPct: 61.2, DiskPct: 72, TempC: &temperature,
		Network: map[string]Traffic{"eth0": {Received: 1_300_000, Sent: 530_000}, "wlan0": {Received: 400, Sent: 100}},
	}
	got, err := newSample(last, current, start, 30*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	if got.TS != start || got.CPUPct != 25 || got.MemPct != 61.2 || got.DiskPct != 72 || got.TempC != &temperature {
		t.Errorf("sample = %+v", got)
	}
	// 300,300 and 30,000 bytes in 30 seconds.
	if got.NetRxBps != 80_080 || got.NetTxBps != 8_000 {
		t.Errorf("network = %d and %d bit/s, want 80080 and 8000", got.NetRxBps, got.NetTxBps)
	}
}

func TestNetworkRate(t *testing.T) {
	const kilobit = 1000 / 8 * 30 // bytes in 30 seconds at 1000 bit/s
	type network = map[string]Traffic
	tests := []struct {
		name          string
		last, current network
		rx, tx        int64
	}{
		{"unchanged", network{"eth0": {500, 500}}, network{"eth0": {500, 500}}, 0, 0},
		{"reset", network{"eth0": {9000, 9000}}, network{"eth0": {100, 100}}, 0, 0},
		{"one counter was reset", network{"eth0": {9000, 0}}, network{"eth0": {100, kilobit}}, 0, 1000},
		{"another one was reset", network{"eth0": {9000, 9000}, "eth1": {0, 0}}, network{"eth0": {0, 0}, "eth1": {kilobit, kilobit}}, 1000, 1000},
		{"new interface", network{}, network{"eth0": {9000, 9000}}, 0, 0},
		{"removed interface", network{"eth0": {9000, 9000}, "eth1": {0, 0}}, network{"eth1": {kilobit, 0}}, 1000, 0},
		{"no interface", network{}, network{}, 0, 0},
		{"beyond 32 bits", network{"eth0": {1 << 40, 0}}, network{"eth0": {1<<40 + kilobit, 0}}, 1000, 0},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := newSample(
				Reading{CPU: CPUTime{1, 2}, Network: tt.last},
				Reading{CPU: CPUTime{2, 4}, Network: tt.current}, start, 30*time.Second)
			if err != nil {
				t.Fatal(err)
			}
			if got.NetRxBps != tt.rx || got.NetTxBps != tt.tx {
				t.Errorf("network = %d and %d bit/s, want %d and %d", got.NetRxBps, got.NetTxBps, tt.rx, tt.tx)
			}
		})
	}
}

func TestPercentagesStayInRange(t *testing.T) {
	network := map[string]Traffic{}
	last := Reading{CPU: CPUTime{Busy: 100, Total: 1000}, Network: network}
	for _, tt := range []struct {
		current        Reading
		cpu, mem, disk float64
	}{
		// The kernel may correct the idle time downwards.
		{Reading{CPU: CPUTime{Busy: 220, Total: 1100}, MemPct: 100.0000001, DiskPct: 101, Network: network}, 100, 100, 100},
		{Reading{CPU: CPUTime{Busy: 90, Total: 1100}, MemPct: -0.1, DiskPct: 0, Network: network}, 0, 0, 0},
	} {
		got, err := newSample(last, tt.current, start, 30*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		if got.CPUPct != tt.cpu || got.MemPct != tt.mem || got.DiskPct != tt.disk {
			t.Errorf("sample = %+v, want %v, %v and %v", got, tt.cpu, tt.mem, tt.disk)
		}
	}
}

func TestNoSampleWithoutAComparison(t *testing.T) {
	network := map[string]Traffic{"eth0": {}}
	last := Reading{CPU: CPUTime{Busy: 1, Total: 2}, Network: network}
	current := Reading{CPU: CPUTime{Busy: 2, Total: 4}, Network: network}
	for name, tt := range map[string]struct {
		last, current Reading
		gap           time.Duration
		ok            bool
	}{
		"complete":            {last, current, 30 * time.Second, true},
		"late":                {last, current, 45 * time.Second, true},
		"cpu unknown":         {Reading{Network: network}, current, 30 * time.Second, false},
		"cpu stands still":    {current, current, 30 * time.Second, false},
		"cpu was reset":       {current, last, 30 * time.Second, false},
		"network unknown":     {Reading{CPU: last.CPU}, current, 30 * time.Second, false},
		"clock was set back":  {last, current, -time.Hour, false},
		"same time":           {last, current, 0, false},
		"clock was set ahead": {last, current, time.Hour, false},
	} {
		if _, err := newSample(tt.last, tt.current, start, tt.gap); (err == nil) != tt.ok {
			t.Errorf("%s: error %v", name, err)
		}
	}
}

func TestTemperature(t *testing.T) {
	sensor := func(name string, value float64) sensors.TemperatureStat {
		return sensors.TemperatureStat{SensorKey: name, Temperature: value}
	}
	for name, tt := range map[string]struct {
		stats []sensors.TemperatureStat
		want  float64 // 0 for none
	}{
		"no sensor":     {nil, 0},
		"intel":         {[]sensors.TemperatureStat{sensor("nvme_composite", 61), sensor("coretemp_core_0", 48), sensor("coretemp_core_1", 52), sensor("acpitz", 27.8)}, 52},
		"amd":           {[]sensors.TemperatureStat{sensor("k10temp_tctl", 45.5), sensor("amdgpu_edge", 60)}, 45.5},
		"raspberry":     {[]sensors.TemperatureStat{sensor("cpu_thermal", 50.1), sensor("rp1_adc", 55)}, 50.1},
		"no processor":  {[]sensors.TemperatureStat{sensor("acpitz", 27.8), sensor("nvme_composite", 38)}, 38},
		"unused inputs": {[]sensors.TemperatureStat{sensor("nct6798_auxtin0", 127), sensor("nct6798_auxtin1", -62), sensor("nct6798_systin", 0)}, 0},
		"broken one":    {[]sensors.TemperatureStat{sensor("coretemp_core_0", 0), sensor("acpitz", 30)}, 30},
	} {
		got := temperature(tt.stats)
		if (got == nil) != (tt.want == 0) || got != nil && math.Abs(*got-tt.want) > 1e-9 {
			t.Errorf("%s: temperature = %v, want %v", name, got, tt.want)
		}
	}
}
