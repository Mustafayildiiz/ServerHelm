package sysinfo

import (
	"io/fs"
	"path"
	"strconv"
	"strings"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

const powerSupplies = "sys/class/power_supply"

// Power returns the state of the battery, or nil if the machine has none.
func (h Host) Power() *api.HostPower {
	supplies, err := fs.ReadDir(h.FS, powerSupplies)
	if err != nil {
		return nil
	}
	var charge, batteries float64
	var health *float64
	discharging, plugged := false, false
	for _, s := range supplies {
		dir := path.Join(powerSupplies, s.Name())
		// The battery of a mouse or a keyboard does not power the machine.
		if h.text(dir, "scope") == "Device" {
			continue
		}
		if h.text(dir, "type") != "Battery" {
			plugged = plugged || h.text(dir, "online") == "1"
			continue
		}
		capacity, ok := h.number(dir, "capacity")
		if !ok || h.text(dir, "present") == "0" {
			continue
		}
		batteries++
		charge += min(max(capacity, 0), 100)
		discharging = discharging || h.text(dir, "status") == "Discharging"
		if v := h.batteryHealth(dir); v != nil && (health == nil || *v < *health) {
			health = v
		}
	}
	if batteries == 0 {
		return nil
	}
	return &api.HostPower{OnBattery: discharging && !plugged, BatteryPct: charge / batteries, BatteryHealthPct: health}
}

// batteryHealth is how much of its first capacity a battery still has.
func (h Host) batteryHealth(dir string) *float64 {
	for _, unit := range []string{"energy", "charge"} {
		full, ok := h.number(dir, unit+"_full")
		design, designed := h.number(dir, unit+"_full_design")
		if ok && designed && full > 0 && design > 0 {
			v := min(full/design*100, 100)
			return &v
		}
	}
	return nil
}

// RebootRequired tells whether an update waits for a restart, or nil where the
// distribution does not say so.
func (h Host) RebootRequired() *bool {
	if _, err := fs.Stat(h.FS, "run/reboot-required"); err == nil {
		required := true
		return &required
	}
	release := h.osRelease()
	for _, id := range strings.Fields(release["ID"] + " " + release["ID_LIKE"]) {
		if id == "debian" || id == "ubuntu" {
			required := false
			return &required
		}
	}
	return nil
}

func (h Host) text(dir, name string) string {
	content, err := fs.ReadFile(h.FS, path.Join(dir, name))
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(content))
}

func (h Host) number(dir, name string) (float64, bool) {
	v, err := strconv.ParseInt(h.text(dir, name), 10, 64)
	return float64(v), err == nil
}
