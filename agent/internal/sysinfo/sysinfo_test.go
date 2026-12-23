package sysinfo

import (
	"os"
	"runtime"
	"strings"
	"testing"
	"testing/fstest"
	"time"
)

func host(files map[string]string) Host {
	fsys := make(fstest.MapFS)
	for path, content := range files {
		fsys[path] = &fstest.MapFile{Data: []byte(content)}
	}
	return Host{FS: fsys}
}

func TestOSInfo(t *testing.T) {
	const ubuntu = "PRETTY_NAME=\"Ubuntu 24.04.1 LTS\"\nNAME=\"Ubuntu\"\nVERSION_ID=\"24.04\"\n"
	tests := []struct {
		name  string
		files map[string]string
		want  string
	}{
		{"name and version", map[string]string{"etc/os-release": ubuntu}, "Ubuntu 24.04"},
		{"fallback path", map[string]string{"usr/lib/os-release": ubuntu}, "Ubuntu 24.04"},
		{"rolling release", map[string]string{"etc/os-release": "NAME=\"Arch Linux\"\nPRETTY_NAME=\"Arch Linux\"\n"}, "Arch Linux"},
		{"no file", nil, runtime.GOOS},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := host(tt.files).OSInfo(); got != tt.want {
				t.Errorf("OSInfo = %q, want %q", got, tt.want)
			}
		})
	}
}

func TestBootedAt(t *testing.T) {
	stat := "cpu  1 2 3\nintr " + strings.Repeat("0 ", 50_000) + "\nctxt 5\nbtime 1769869920\nprocesses 9\n"
	got := host(map[string]string{"proc/stat": stat}).BootedAt()
	if want := time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC); got == nil || !got.Equal(want) {
		t.Errorf("BootedAt = %v, want %v", got, want)
	}
	for name, files := range map[string]map[string]string{
		"no file":  nil,
		"no btime": {"proc/stat": "cpu 1 2 3\n"},
		"garbage":  {"proc/stat": "btime soon\n"},
	} {
		if got := host(files).BootedAt(); got != nil {
			t.Errorf("%s: BootedAt = %v, want nil", name, got)
		}
	}
}

func TestRealHost(t *testing.T) {
	h := Host{FS: os.DirFS("/")}
	if h.OSInfo() == "" {
		t.Error("OSInfo is empty")
	}
	if runtime.GOOS == "linux" && h.BootedAt() == nil {
		t.Error("BootedAt is unknown on Linux")
	}
}
