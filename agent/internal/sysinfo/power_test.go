package sysinfo

import (
	"math"
	"testing"
)

func supply(name string, values map[string]string) map[string]string {
	files := make(map[string]string)
	for key, value := range values {
		files["sys/class/power_supply/"+name+"/"+key] = value + "\n"
	}
	return files
}

func join(all ...map[string]string) map[string]string {
	files := make(map[string]string)
	for _, some := range all {
		for path, content := range some {
			files[path] = content
		}
	}
	return files
}

func TestPower(t *testing.T) {
	battery := func(status, capacity string) map[string]string {
		return supply("BAT1", map[string]string{
			"type": "Battery", "status": status, "capacity": capacity, "present": "1",
			"charge_full": "2730000", "charge_full_design": "3740000",
		})
	}
	mains := func(online string) map[string]string {
		return supply("ACAD", map[string]string{"type": "Mains", "online": online})
	}
	mouse := supply("hidpp_battery_0", map[string]string{"type": "Battery", "scope": "Device", "status": "Discharging", "capacity": "12"})
	second := supply("BAT2", map[string]string{"type": "Battery", "status": "Unknown", "capacity": "50", "energy_full": "30", "energy_full_design": "60"})
	const worn = 2730000.0 / 3740000 * 100

	tests := []struct {
		name      string
		files     map[string]string
		none      bool
		onBattery bool
		charge    float64
		health    float64 // 0 means unknown
	}{
		{name: "no folder", none: true},
		{name: "desktop", files: mains("1"), none: true},
		{name: "desktop with a mouse", files: join(mains("1"), mouse), none: true},
		{name: "plugged in", files: join(mains("1"), battery("Full", "100")), charge: 100, health: worn},
		{name: "unplugged", files: join(mains("0"), battery("Discharging", "64"), mouse), onBattery: true, charge: 64, health: worn},
		{name: "weak charger", files: join(mains("1"), battery("Discharging", "64")), charge: 64, health: worn},
		{name: "two batteries", files: join(mains("0"), battery("Discharging", "100"), second), onBattery: true, charge: 75, health: 50},
		{name: "health unknown", files: supply("BAT0", map[string]string{"type": "Battery", "status": "Discharging", "capacity": "8"}), onBattery: true, charge: 8},
		{name: "unreadable", files: supply("BAT0", map[string]string{"type": "Battery", "status": "Discharging", "capacity": "many"}), none: true},
		{name: "empty slot", files: supply("BAT0", map[string]string{"type": "Battery", "capacity": "0", "present": "0"}), none: true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := host(tt.files).Power()
			if got == nil || tt.none {
				if (got == nil) != tt.none {
					t.Errorf("Power = %+v", got)
				}
				return
			}
			health := 0.0
			if got.BatteryHealthPct != nil {
				health = *got.BatteryHealthPct
			}
			if got.OnBattery != tt.onBattery || got.BatteryPct != tt.charge || math.Abs(health-tt.health) > 0.001 {
				t.Errorf("Power = %+v with health %v", got, health)
			}
		})
	}
}

func TestRebootRequired(t *testing.T) {
	yes, no := true, false
	ubuntu := map[string]string{"etc/os-release": "NAME=\"Ubuntu\"\nID=ubuntu\nID_LIKE=debian\n"}
	for name, tt := range map[string]struct {
		files map[string]string
		want  *bool
	}{
		"required":  {join(ubuntu, map[string]string{"run/reboot-required": "*** System restart required ***\n"}), &yes},
		"not":       {ubuntu, &no},
		"no notice": {map[string]string{"etc/os-release": "ID=arch\n"}, nil},
	} {
		got := host(tt.files).RebootRequired()
		if (got == nil) != (tt.want == nil) || got != nil && *got != *tt.want {
			t.Errorf("%s: RebootRequired = %v", name, got)
		}
	}
}
