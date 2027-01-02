package systemd

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

// TestManager changes the machine, so it runs only in CI, as root.
func TestManager(t *testing.T) {
	if os.Getenv("SYSTEMD_TEST") == "" {
		t.Skip("SYSTEMD_TEST is not set")
	}
	const name = "serverhelm-test.service"
	m, ctx := Manager{Clock: clock.System{}}, context.Background()
	unit := func(command string) []byte {
		return []byte("[Service]\nType=exec\nExecStart=" + command + "\nRestart=always\nRestartSec=5\n[Install]\nWantedBy=multi-user.target\n")
	}
	want := func(active bool) {
		t.Helper()
		if got, err := m.Active(ctx, name); err != nil || got != active {
			t.Errorf("active = %v, %v, want %v", got, err, active)
		}
	}
	defer func() { _ = m.Remove(ctx, name) }()
	want(false)
	for range 2 { // the second time replaces it
		if err := m.Install(ctx, name, unit("/bin/sleep 600")); err != nil {
			t.Fatal(err)
		}
		want(true)
	}
	if _, err := os.Lstat("/etc/systemd/system/multi-user.target.wants/" + name); err != nil {
		t.Errorf("does not start with the machine: %v", err)
	}
	if err := m.Install(ctx, name, unit("/bin/false")); !errors.Is(err, ErrNotRunning) {
		t.Errorf("a program that ends at once: %v", err)
	}
	for range 2 {
		if err := m.Remove(ctx, name); err != nil {
			t.Fatal(err)
		}
	}
	want(false)
	left, _ := filepath.Glob(unitDir + "/*serverhelm-test*")
	if len(left) != 0 {
		t.Errorf("left behind: %v", left)
	}
}
