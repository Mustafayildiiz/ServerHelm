package metrics

import (
	"context"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"github.com/shirou/gopsutil/v4/common"
)

const (
	procStat = "cpu  1000 200 300 8000 400 10 20 30 50 0\ncpu0 1000 200 300 8000 400 10 20 30 50 0\nbtime 1769817600\n"
	// 25 % of the memory is in use; "free" would say 90 %.
	procMeminfo = "MemTotal:        8000000 kB\nMemFree:          800000 kB\nMemAvailable:    6000000 kB\nBuffers:          100000 kB\nCached:          5000000 kB\n"
	procNetDev  = `Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo: 111 1 0 0 0 0 0 0 111 1 0 0 0 0 0 0
  eth0: 1000 1 0 0 0 0 0 0 2000 1 0 0 0 0 0 0
docker0: 333 1 0 0 0 0 0 0 333 1 0 0 0 0 0 0
br-0a1b2c: 444 1 0 0 0 0 0 0 444 1 0 0 0 0 0 0
veth1234: 555 1 0 0 0 0 0 0 555 1 0 0 0 0 0 0
   wg0: 666 1 0 0 0 0 0 0 777 1 0 0 0 0 0 0
`
)

// machine returns a host that sees only the given files, and the context that
// makes gopsutil use them.
func machine(t *testing.T, files map[string]string) (*Host, context.Context) {
	t.Helper()
	root := t.TempDir()
	for name, content := range files {
		path := filepath.Join(root, name)
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte(content), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	ctx := context.WithValue(t.Context(), common.EnvKey, common.EnvMap{
		common.HostProcEnvKey: filepath.Join(root, "proc"),
		common.HostSysEnvKey:  filepath.Join(root, "sys"),
	})
	return &Host{FS: os.DirFS(root), DiskPath: root}, ctx
}

func TestHostReadsTheKernel(t *testing.T) {
	host, ctx := machine(t, map[string]string{
		"proc/stat": procStat, "proc/meminfo": procMeminfo, "proc/net/dev": procNetDev,
		"sys/class/net/eth0/device/vendor":   "0x8086\n",
		"sys/class/net/docker0/address":      "02:42:00:00:00:00\n",
		"sys/class/hwmon/hwmon0/name":        "coretemp\n",
		"sys/class/hwmon/hwmon0/temp1_input": "48000\n",
		"sys/class/hwmon/hwmon0/temp1_label": "Package id 0\n",
		"sys/class/hwmon/hwmon1/name":        "nvme\n",
		"sys/class/hwmon/hwmon1/temp1_input": "61850\n",
	})
	got, err := host.Read(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if got.CPU.Total == 0 || got.CPU.Busy/got.CPU.Total != 1560.0/9960 {
		t.Errorf("cpu = %+v, want 1560 of 9960 ticks", got.CPU)
	}
	if got.MemPct != 25 {
		t.Errorf("memory = %v %%, want 25", got.MemPct)
	}
	if got.Memory == nil || *got.Memory != (Amount{Used: 2000000 << 10, Total: 8000000 << 10}) {
		t.Errorf("memory = %+v, want 2000000 of 8000000 kB", got.Memory)
	}
	if got.Disk == nil || got.Disk.Used <= 0 || got.Disk.Used > got.Disk.Total {
		t.Errorf("disk = %+v", got.Disk)
	}
	if got.DiskPct <= 0 || got.DiskPct > 100 {
		t.Errorf("disk = %v %%", got.DiskPct)
	}
	if got.TempC == nil || *got.TempC != 48 {
		t.Errorf("temperature = %v, want 48", got.TempC)
	}
	if want := map[string]Traffic{"eth0": {Received: 1000, Sent: 2000}}; !reflect.DeepEqual(got.Network, want) {
		t.Errorf("network = %v, want %v", got.Network, want)
	}
}

// The usual case on WSL2, in a virtual machine and in a container.
func TestHostWithoutHardware(t *testing.T) {
	host, ctx := machine(t, map[string]string{
		"proc/stat": procStat, "proc/meminfo": procMeminfo, "proc/net/dev": procNetDev,
	})
	got, err := host.Read(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if got.TempC != nil {
		t.Errorf("temperature = %v, want none", *got.TempC)
	}
	want := map[string]Traffic{"eth0": {Received: 1000, Sent: 2000}, "wg0": {Received: 666, Sent: 777}}
	if !reflect.DeepEqual(got.Network, want) {
		t.Errorf("network = %v, want %v", got.Network, want)
	}
}

func TestHostReportsWhatIsMissing(t *testing.T) {
	complete := map[string]string{"proc/stat": procStat, "proc/meminfo": procMeminfo, "proc/net/dev": procNetDev}
	for path, text := range map[string]string{
		"proc/stat": "read cpu", "proc/meminfo": "read memory", "proc/net/dev": "read network",
	} {
		host, ctx := machine(t, complete)
		if err := os.Remove(filepath.Join(host.DiskPath, path)); err != nil {
			t.Fatal(err)
		}
		got, err := host.Read(ctx)
		if err == nil || !strings.Contains(err.Error(), text) {
			t.Errorf("without %s: error %v, want %q", path, err, text)
		}
		if got.DiskPct == 0 {
			t.Errorf("without %s the disk was not read either", path)
		}
	}

	host, ctx := machine(t, complete)
	host.DiskPath = filepath.Join(host.DiskPath, "missing")
	got, err := host.Read(ctx)
	if !errors.Is(err, fs.ErrNotExist) || !strings.Contains(err.Error(), "read disk "+host.DiskPath) {
		t.Errorf("wrong disk path: error %v", err)
	}
	if got.CPU.Total == 0 || got.MemPct != 25 || got.Network == nil {
		t.Errorf("wrong disk path: the rest is missing in %+v", got)
	}
}

func TestDiskThatDoesNotAnswer(t *testing.T) {
	hanging := make(chan diskResult, 1)
	host := &Host{DiskPath: t.TempDir(), disk: hanging}
	stopped, stop := context.WithCancel(t.Context())
	stop()
	for range 2 {
		if _, _, err := host.readDisk(stopped); !errors.Is(err, context.Canceled) {
			t.Errorf("error = %v, want canceled", err)
		}
		if host.disk != hanging {
			t.Fatal("a second request was started")
		}
	}
	hanging <- diskResult{percent: 42}
	if got, _, err := host.readDisk(t.Context()); got != 42 || err != nil {
		t.Errorf("late answer = %v, %v", got, err)
	}
	if got, _, err := host.readDisk(t.Context()); got <= 0 || got == 42 || err != nil {
		t.Errorf("next answer = %v, %v", got, err)
	}
}
