package metrics

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"slices"
	"strings"
	"time"

	"github.com/shirou/gopsutil/v4/cpu"
	"github.com/shirou/gopsutil/v4/disk"
	"github.com/shirou/gopsutil/v4/mem"
	"github.com/shirou/gopsutil/v4/net"
	"github.com/shirou/gopsutil/v4/sensors"
)

// diskTimeout bounds the only reading that can hang: DISK_PATH may be a network
// drive whose server is gone.
const diskTimeout = 5 * time.Second

// maxTemperature is the highest value that is taken for real, in °C. Inputs of
// a mainboard without a sensor often report 127.
const maxTemperature = 120

// cpuSensors are the beginnings of the names that the kernel gives to
// processor sensors.
var cpuSensors = []string{"coretemp", "k10temp", "zenpower", "x86_pkg_temp", "cpu"}

// virtualInterfaces are the beginnings of the names of interfaces that repeat
// the traffic of others or of the machine with itself.
var virtualInterfaces = []string{"docker", "br-", "veth"}

// Host reads the machine that the agent runs on. Only /proc, /sys and the
// usage of DiskPath are read; no program is started.
type Host struct {
	// FS is the root file system, usually os.DirFS("/").
	FS fs.FS
	// DiskPath is any path on the file system to report.
	DiskPath string

	disk chan diskResult // the request that has not been answered yet
}

type diskResult struct {
	percent float64
	amount  *Amount
	err     error
}

// Read implements Source.
func (h *Host) Read(ctx context.Context) (Reading, error) {
	var r Reading
	var cpuErr, memErr, diskErr, netErr error
	r.CPU, cpuErr = readCPU(ctx)
	r.MemPct, r.Memory, memErr = readMemory(ctx)
	r.DiskPct, r.Disk, diskErr = h.readDisk(ctx)
	r.Network, netErr = h.readNetwork(ctx)
	// The error can come with values, because some sensors work and some do not.
	// Without any the temperature is unknown, which is normal.
	temperatures, _ := sensors.TemperaturesWithContext(ctx)
	r.TempC = temperature(temperatures)
	return r, errors.Join(cpuErr, memErr, diskErr, netErr)
}

func readCPU(ctx context.Context) (CPUTime, error) {
	times, err := cpu.TimesWithContext(ctx, false)
	if err != nil {
		return CPUTime{}, fmt.Errorf("read cpu: %w", err)
	}
	if len(times) == 0 {
		return CPUTime{}, errors.New("read cpu: no values")
	}
	t := times[0]
	// Guest time is left out, because it is part of the user time.
	busy := t.User + t.Nice + t.System + t.Irq + t.Softirq + t.Steal
	return CPUTime{Busy: busy, Total: busy + t.Idle + t.Iowait}, nil
}

func readMemory(ctx context.Context) (float64, *Amount, error) {
	memory, err := mem.VirtualMemoryWithContext(ctx)
	if err != nil {
		return 0, nil, fmt.Errorf("read memory: %w", err)
	}
	if memory.Total == 0 {
		return 0, nil, errors.New("read memory: no values")
	}
	return memory.UsedPercent, newAmount(memory.Used, memory.Total), nil
}

// readDisk gives up after a while, but the request itself cannot be canceled.
// The next call waits for the same one instead of adding another.
func (h *Host) readDisk(ctx context.Context) (float64, *Amount, error) {
	ctx, cancel := context.WithTimeout(ctx, diskTimeout)
	defer cancel()
	if h.disk == nil {
		result := make(chan diskResult, 1)
		h.disk = result
		go func() {
			usage, err := disk.Usage(h.DiskPath)
			switch {
			case err != nil:
				result <- diskResult{err: err}
			case usage.Total == 0:
				result <- diskResult{err: errors.New("the file system has no size")}
			default:
				result <- diskResult{percent: usage.UsedPercent, amount: newAmount(usage.Used, usage.Total)}
			}
		}()
	}
	select {
	case <-ctx.Done():
		return 0, nil, fmt.Errorf("read disk %s: %w", h.DiskPath, ctx.Err())
	case result := <-h.disk:
		h.disk = nil
		if result.err != nil {
			return 0, nil, fmt.Errorf("read disk %s: %w", h.DiskPath, result.err)
		}
		return result.percent, result.amount, nil
	}
}

func (h *Host) readNetwork(ctx context.Context) (map[string]Traffic, error) {
	counters, err := net.IOCountersWithContext(ctx, true)
	if err != nil {
		return nil, fmt.Errorf("read network: %w", err)
	}
	physical, other := make(map[string]Traffic), make(map[string]Traffic)
	for _, c := range counters {
		traffic := Traffic{Received: c.BytesRecv, Sent: c.BytesSent}
		if _, err := fs.Stat(h.FS, "sys/class/net/"+c.Name+"/device"); err == nil {
			physical[c.Name] = traffic
		} else if c.Name != "lo" && !hasPrefix(c.Name, virtualInterfaces) {
			other[c.Name] = traffic
		}
	}
	// Bridges, tunnels and the like carry the same traffic once more.
	if len(physical) > 0 {
		return physical, nil
	}
	return other, nil // in a container there is no hardware
}

// temperature returns the highest value of the processor. Without a known
// processor sensor it is the highest of all, and nil if there is none.
func temperature(stats []sensors.TemperatureStat) *float64 {
	var processor, highest *float64
	for _, s := range stats {
		value := s.Temperature
		if value <= 0 || value > maxTemperature {
			continue
		}
		if highest == nil || value > *highest {
			highest = &value
		}
		if hasPrefix(strings.ToLower(s.SensorKey), cpuSensors) && (processor == nil || value > *processor) {
			processor = &value
		}
	}
	if processor != nil {
		return processor
	}
	return highest
}

func hasPrefix(name string, prefixes []string) bool {
	return slices.ContainsFunc(prefixes, func(p string) bool { return strings.HasPrefix(name, p) })
}
