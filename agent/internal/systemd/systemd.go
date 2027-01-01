// Package systemd installs and removes units through the D-Bus interface of systemd,
// because the agent must not start programs such as systemctl.
package systemd

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/godbus/dbus/v5"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

const (
	destination = "org.freedesktop.systemd1"
	managerPath = "/org/freedesktop/systemd1"
	manager     = destination + ".Manager."
	unitDir     = "/etc/systemd/system"

	jobTimeout = 30 * time.Second
	checkEvery = 200 * time.Millisecond
	// settleTime is enough for a program to end because of wrong settings.
	settleTime = 2 * time.Second
)

// ErrNotRunning means that a unit ended right after its start.
var ErrNotRunning = errors.New("unit is not running")

// Manager is the systemd of this machine.
type Manager struct {
	Clock clock.Clock
}

// Install writes the unit, enables it and (re)starts it.
func (m Manager) Install(ctx context.Context, name string, content []byte) error {
	return m.with(ctx, func(ctx context.Context, bus dbus.BusObject) error {
		if err := writeUnit(name, content); err != nil {
			return err
		}
		if err := call(ctx, bus, "Reload"); err != nil {
			return err
		}
		if err := call(ctx, bus, "EnableUnitFiles", []string{name}, false, true); err != nil {
			return err
		}
		if err := call(ctx, bus, "RestartUnit", name, "replace"); err != nil {
			return err
		}
		if _, err := m.settled(ctx, bus, name); err != nil {
			return err
		}
		if err := clock.Sleep(ctx, m.Clock, settleTime); err != nil {
			return err
		}
		if state, err := m.settled(ctx, bus, name); err != nil || state != "active" {
			return errors.Join(ErrNotRunning, err)
		}
		return nil
	})
}

// Remove stops the unit and deletes it. A missing unit is not an error.
func (m Manager) Remove(ctx context.Context, name string) error {
	if _, err := os.Lstat(filepath.Join(unitDir, name)); errors.Is(err, os.ErrNotExist) {
		return nil
	}
	return m.with(ctx, func(ctx context.Context, bus dbus.BusObject) error {
		if err := call(ctx, bus, "StopUnit", name, "replace"); err != nil && !isNoSuchUnit(err) {
			return err
		}
		if _, err := m.settled(ctx, bus, name); err != nil {
			return err
		}
		if err := call(ctx, bus, "DisableUnitFiles", []string{name}, false); err != nil {
			return err
		}
		if err := os.Remove(filepath.Join(unitDir, name)); err != nil && !errors.Is(err, os.ErrNotExist) {
			return err
		}
		_ = call(ctx, bus, "ResetFailedUnit", name)
		return call(ctx, bus, "Reload")
	})
}

// Active reports whether the unit is running.
func (m Manager) Active(ctx context.Context, name string) (active bool, err error) {
	err = m.with(ctx, func(ctx context.Context, bus dbus.BusObject) error {
		state, err := m.settled(ctx, bus, name)
		active = state == "active"
		return err
	})
	return active, err
}

func (m Manager) with(ctx context.Context, work func(context.Context, dbus.BusObject) error) error {
	ctx, cancel := context.WithTimeout(ctx, jobTimeout)
	defer cancel()
	conn, err := dbus.ConnectSystemBus(dbus.WithContext(ctx))
	if err != nil {
		return fmt.Errorf("connect to systemd: %w", err)
	}
	defer func() { _ = conn.Close() }()
	return work(ctx, conn.Object(destination, managerPath))
}

func call(ctx context.Context, bus dbus.BusObject, method string, args ...any) error {
	if err := bus.CallWithContext(ctx, manager+method, 0, args...).Err; err != nil {
		return fmt.Errorf("systemd %s: %w", method, err)
	}
	return nil
}

// settled waits until no start or stop of the unit is going on, and returns its state. A
// unit that waits for its next restart has failed.
func (m Manager) settled(ctx context.Context, bus dbus.BusObject, name string) (string, error) {
	for {
		var states [][]any
		err := bus.CallWithContext(ctx, manager+"ListUnitsByNames", 0, []string{name}).Store(&states)
		if err != nil {
			return "", fmt.Errorf("systemd ListUnitsByNames: %w", err)
		}
		// name, description, load state, active state, sub state, followed, path, job id, …
		if len(states) != 1 || len(states[0]) < 8 {
			return "", errors.New("systemd ListUnitsByNames: unexpected answer")
		}
		state, _ := states[0][3].(string)
		if sub, _ := states[0][4].(string); strings.HasPrefix(sub, "auto-restart") {
			return "failed", nil
		}
		if job, _ := states[0][7].(uint32); job == 0 && state != "activating" && state != "deactivating" {
			return state, nil
		}
		if err := clock.Sleep(ctx, m.Clock, checkEvery); err != nil {
			return "", err
		}
	}
}

func isNoSuchUnit(err error) bool {
	var busErr dbus.Error
	return errors.As(err, &busErr) && busErr.Name == destination+".NoSuchUnit"
}

func writeUnit(name string, content []byte) error {
	f, err := os.CreateTemp(unitDir, "."+name+"-*")
	if err != nil {
		return err
	}
	defer func() { _ = os.Remove(f.Name()) }() // gone after the rename
	_, err = f.Write(content)
	if err := errors.Join(err, f.Chmod(0o644), f.Close()); err != nil {
		return err
	}
	return os.Rename(f.Name(), filepath.Join(unitDir, name))
}
