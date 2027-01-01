package service

import (
	"encoding/json"
	"fmt"
)

// maxPingMS is how long the agent waits for a connection.
const maxPingMS = 3000

// HostSystem is the state of a machine that changes with every heartbeat, see
// docs/moduller/telemetri.md. A nil field is unknown.
type HostSystem struct {
	PingMS         *int64     `json:"ping_ms"`
	Power          *HostPower `json:"power"` // nil without a battery
	MemUsedBytes   *int64     `json:"mem_used_bytes"`
	MemTotalBytes  *int64     `json:"mem_total_bytes"`
	DiskUsedBytes  *int64     `json:"disk_used_bytes"`
	DiskTotalBytes *int64     `json:"disk_total_bytes"`
	RebootRequired *bool      `json:"reboot_required"`
}

// HostPower is the state of the battery.
type HostPower struct {
	OnBattery        *bool    `json:"on_battery"`
	BatteryPct       *float32 `json:"battery_pct"`
	BatteryHealthPct *float32 `json:"battery_health_pct"`
}

// parseHostSystem reads what an agent reported. A bad value only costs its own
// field: the heartbeat must keep the server online. It returns nil if nothing is
// known.
func parseHostSystem(raw json.RawMessage) *HostSystem {
	var s HostSystem
	// On a wrong type the decoder goes on with the other fields.
	_ = json.Unmarshal(raw, &s)

	if s.PingMS != nil && (*s.PingMS < 1 || *s.PingMS > maxPingMS) {
		s.PingMS = nil
	}
	if s.Power != nil {
		if s.Power.OnBattery == nil || !validPercent(s.Power.BatteryPct) {
			s.Power = nil
		} else if !validPercent(s.Power.BatteryHealthPct) {
			s.Power.BatteryHealthPct = nil
		}
	}
	if !validAmount(s.MemUsedBytes, s.MemTotalBytes) {
		s.MemUsedBytes, s.MemTotalBytes = nil, nil
	}
	if !validAmount(s.DiskUsedBytes, s.DiskTotalBytes) {
		s.DiskUsedBytes, s.DiskTotalBytes = nil, nil
	}
	if s == (HostSystem{}) {
		return nil
	}
	return &s
}

func validPercent(v *float32) bool {
	return v != nil && *v >= 0 && *v <= 100
}

func validAmount(used, total *int64) bool {
	return used != nil && total != nil && *total > 0 && *used >= 0 && *used <= *total
}

// encodeHostSystem returns the value of servers.system_info, nil for NULL.
func encodeHostSystem(s *HostSystem) ([]byte, error) {
	if s == nil {
		return nil, nil
	}
	raw, err := json.Marshal(s)
	if err != nil {
		return nil, fmt.Errorf("encode system info: %w", err)
	}
	return raw, nil
}

// decodeHostSystem reads servers.system_info.
func decodeHostSystem(raw []byte) (*HostSystem, error) {
	if raw == nil {
		return nil, nil
	}
	var s HostSystem
	if err := json.Unmarshal(raw, &s); err != nil {
		return nil, fmt.Errorf("decode system info: %w", err)
	}
	return &s, nil
}
