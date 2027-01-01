package api

import "time"

// MaxSamplesPerRequest is the largest number of samples POST /metrics accepts.
const MaxSamplesPerRequest = 120

// PairStartRequest is the body of POST /pair/start.
type PairStartRequest struct {
	Version string `json:"version"`
	OSInfo  string `json:"os_info"`
}

// PairStartResponse is the answer to POST /pair/start.
type PairStartResponse struct {
	// Code is shown to the user, formatted like "K7F2-9QXM".
	Code          string    `json:"code"`
	PairingSecret Secret    `json:"pairing_secret"`
	ExpiresAt     time.Time `json:"expires_at"`
}

// PairState is the progress of a pairing.
type PairState string

// Pairing states.
const (
	PairPending  PairState = "pending"
	PairApproved PairState = "approved"
	PairExpired  PairState = "expired"
)

// PairStatusResponse is the answer to GET /pair/status. AgentToken and
// ServerName are set only when Status is PairApproved, and the backend returns
// them only once.
type PairStatusResponse struct {
	Status     PairState `json:"status"`
	AgentToken Secret    `json:"agent_token"`
	ServerName string    `json:"server_name"`
}

// HeartbeatRequest is the body of POST /heartbeat.
type HeartbeatRequest struct {
	Version string `json:"version"`
	OSInfo  string `json:"os_info"`
	// BootedAt is nil when the boot time is unknown.
	BootedAt *time.Time `json:"booted_at"`
	System   HostSystem `json:"system"`
}

// HostSystem is the state of the machine. Every field is nil when unknown.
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
	OnBattery        bool     `json:"on_battery"`
	BatteryPct       float64  `json:"battery_pct"`
	BatteryHealthPct *float64 `json:"battery_health_pct"`
}

// HeartbeatResponse is the answer to POST /heartbeat.
type HeartbeatResponse struct {
	ServerTime time.Time `json:"server_time"`
}

// Sample is one metric measurement.
type Sample struct {
	TS      time.Time `json:"ts"`
	CPUPct  float64   `json:"cpu_pct"`
	MemPct  float64   `json:"mem_pct"`
	DiskPct float64   `json:"disk_pct"`
	// TempC is nil when the server has no temperature sensor.
	TempC    *float64 `json:"temp_c"`
	NetRxBps int64    `json:"net_rx_bps"`
	NetTxBps int64    `json:"net_tx_bps"`
}

// MetricsResponse is the answer to POST /metrics.
type MetricsResponse struct {
	Accepted int `json:"accepted"`
	Dropped  int `json:"dropped"`
}

// ServiceKind is the type of a service.
type ServiceKind string

// Service kinds.
const (
	KindContainer  ServiceKind = "container"
	KindGameServer ServiceKind = "game_server"
)

// ServiceStatus is the state of a service as reported by the agent.
type ServiceStatus string

// Service states.
const (
	ServiceRunning    ServiceStatus = "running"
	ServiceStopped    ServiceStatus = "stopped"
	ServiceRestarting ServiceStatus = "restarting"
	ServiceUnhealthy  ServiceStatus = "unhealthy"
)

// AgentService is one shared container.
type AgentService struct {
	ExternalRef string      `json:"external_ref"`
	Name        string      `json:"name"`
	Kind        ServiceKind `json:"kind"`
	Image       string      `json:"image"`
	// GroupName is the Compose project, empty outside Compose.
	GroupName string `json:"group_name,omitempty"`
	// MemLimitBytes is nil when the container has no memory limit.
	MemLimitBytes *int64        `json:"mem_limit_bytes"`
	Status        ServiceStatus `json:"status"`
}

// CommandAction is the operation a command asks for. The backend may send a
// value that is not listed here; the agent must reject it.
type CommandAction string

// Command actions.
const (
	ActionStart    CommandAction = "start"
	ActionStop     CommandAction = "stop"
	ActionRestart  CommandAction = "restart"
	ActionLogsTail CommandAction = "logs_tail"
)

// CommandArgs holds the arguments of a command.
type CommandArgs struct {
	// Lines is used by ActionLogsTail only and is zero otherwise.
	Lines int `json:"lines"`
}

// AgentCommand is a command waiting for the agent.
type AgentCommand struct {
	ID          string        `json:"id"`
	Action      CommandAction `json:"action"`
	ExternalRef string        `json:"external_ref"`
	Args        CommandArgs   `json:"args"`
	ExpiresAt   time.Time     `json:"expires_at"`
}

// CommandOutcome is the final result of a command.
type CommandOutcome string

// Command outcomes.
const (
	OutcomeSucceeded CommandOutcome = "succeeded"
	OutcomeFailed    CommandOutcome = "failed"
	OutcomeRejected  CommandOutcome = "rejected"
)

// CommandResult is the body of POST /commands/{id}/result.
type CommandResult struct {
	Outcome CommandOutcome `json:"outcome"`
	Message *string        `json:"message,omitempty"`
	Output  *string        `json:"output,omitempty"`
}
