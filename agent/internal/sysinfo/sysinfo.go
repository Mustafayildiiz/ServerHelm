// Package sysinfo reads facts about the host that a heartbeat reports.
package sysinfo

import (
	"bufio"
	"io/fs"
	"runtime"
	"strconv"
	"strings"
	"time"
)

// Host reads from the root file system, usually os.DirFS("/").
type Host struct {
	FS fs.FS
}

// OSInfo returns the distribution name and version, like "Ubuntu 24.04". It
// falls back to the name of the operating system.
func (h Host) OSInfo() string {
	release := h.osRelease()
	if name, version := release["NAME"], release["VERSION_ID"]; name != "" && version != "" {
		return name + " " + version
	}
	if pretty := release["PRETTY_NAME"]; pretty != "" {
		return pretty
	}
	return runtime.GOOS
}

func (h Host) osRelease() map[string]string {
	values := make(map[string]string)
	for _, path := range []string{"etc/os-release", "usr/lib/os-release"} {
		content, err := fs.ReadFile(h.FS, path)
		if err != nil {
			continue
		}
		for line := range strings.Lines(string(content)) {
			key, value, ok := strings.Cut(strings.TrimSpace(line), "=")
			if ok {
				values[key] = strings.Trim(value, `"'`)
			}
		}
		break
	}
	return values
}

// BootedAt returns the boot time, or nil when it is unknown. The kernel derives
// it from the current wall clock, so it is worth reading again after the clock
// may have been corrected.
func (h Host) BootedAt() *time.Time {
	f, err := h.FS.Open("proc/stat")
	if err != nil {
		return nil
	}
	defer func() { _ = f.Close() }()

	scanner := bufio.NewScanner(f)
	// The interrupt line can be far longer than the default limit.
	scanner.Buffer(nil, 1<<20)
	for scanner.Scan() {
		value, ok := strings.CutPrefix(scanner.Text(), "btime ")
		if !ok {
			continue
		}
		seconds, err := strconv.ParseInt(strings.TrimSpace(value), 10, 64)
		if err != nil || seconds <= 0 {
			return nil
		}
		t := time.Unix(seconds, 0).UTC()
		return &t
	}
	return nil
}
