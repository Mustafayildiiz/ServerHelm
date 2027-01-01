package handler

import (
	"net/http"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

func (a *API) serverRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers", Access: AccessVerified, Handler: a.listServers},
		{Method: http.MethodPost, Path: "/api/v1/servers", Access: AccessVerified, Handler: a.createServer},
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}", Access: AccessVerified, Handler: a.getServer},
		{Method: http.MethodPatch, Path: "/api/v1/servers/{id}", Access: AccessVerified, Handler: a.updateServer},
		{Method: http.MethodDelete, Path: "/api/v1/servers/{id}", Access: AccessVerified, Handler: a.deleteServer},
		{Method: http.MethodPost, Path: "/api/v1/servers/{id}/pair", Access: AccessVerified, UserLimit: a.limitByUser(10, time.Minute), Handler: a.pairServer},
		{Method: http.MethodPost, Path: "/api/v1/servers/{id}/agent/revoke", Access: AccessVerified, Handler: a.revokeAgent},
	}
}

type serverResponse struct {
	ID              uuid.UUID          `json:"id"`
	Name            string             `json:"name"`
	Description     *string            `json:"description"`
	Status          string             `json:"status"`
	Health          service.Health     `json:"health"`
	LastSeenAt      *time.Time         `json:"last_seen_at"`
	BootedAt        *time.Time         `json:"booted_at"`
	OSInfo          *string            `json:"os_info"`
	AgentVersion    *string            `json:"agent_version"`
	AgentPaired     bool               `json:"agent_paired"`
	MyRole          authz.Role         `json:"my_role"`
	Capabilities    []authz.Permission `json:"capabilities"`
	AssignableRoles []authz.Role       `json:"assignable_roles"`
	OpenAlertCount  int64              `json:"open_alert_count"`
	ServiceCount    int64              `json:"service_count"`
	MemberCount     int64              `json:"member_count"`
	LatestMetrics   *metricsResponse   `json:"latest_metrics"`
	System          *systemResponse    `json:"system"`
	// Terminal is null for members who may not open one.
	Terminal  *service.TerminalState `json:"terminal"`
	CreatedAt time.Time              `json:"created_at"`
}

// systemResponse adds the network speed of the latest sample to what the last
// heartbeat reported.
type systemResponse struct {
	service.HostSystem
	NetRxBps *int64 `json:"net_rx_bps"`
	NetTxBps *int64 `json:"net_tx_bps"`
}

// metricsResponse keeps float32: 61.2 widened to float64 would print as 61.20000076.
type metricsResponse struct {
	TS      time.Time `json:"ts"`
	CPUPct  float32   `json:"cpu_pct"`
	MemPct  float32   `json:"mem_pct"`
	DiskPct float32   `json:"disk_pct"`
	TempC   *float32  `json:"temp_c"`
}

func newServerResponse(s service.ServerDetails, now time.Time) serverResponse {
	res := serverResponse{
		ID:              s.ID,
		Name:            s.Name,
		Description:     textPtr(s.Description),
		Status:          s.Status,
		Health:          s.Health,
		LastSeenAt:      utcPtr(s.LastSeenAt),
		BootedAt:        utcPtr(s.BootedAt),
		OSInfo:          textPtr(s.OsInfo),
		AgentVersion:    textPtr(s.AgentVersion),
		AgentPaired:     s.AgentPaired,
		MyRole:          s.Membership.Role,
		Capabilities:    s.Membership.Capabilities(),
		AssignableRoles: s.AssignableRoles,
		OpenAlertCount:  s.OpenAlertCount,
		ServiceCount:    s.ServiceCount,
		MemberCount:     s.MemberCount,
		CreatedAt:       s.CreatedAt.UTC(),
	}
	if s.MetricsTs != nil {
		res.LatestMetrics = &metricsResponse{
			TS:      s.MetricsTs.UTC(),
			CPUPct:  s.CpuPct.Float32,
			MemPct:  s.MemPct.Float32,
			DiskPct: s.DiskPct.Float32,
		}
		if s.TempC.Valid {
			res.LatestMetrics.TempC = &s.TempC.Float32
		}
	}
	if slices.Contains(res.Capabilities, authz.TerminalOpen) {
		state := s.TerminalState(now)
		res.Terminal = &state
	}
	if s.System != nil || s.MetricsTs != nil {
		res.System = &systemResponse{}
		if s.System != nil {
			res.System.HostSystem = *s.System
		}
		if s.MetricsTs != nil {
			res.System.NetRxBps, res.System.NetTxBps = &s.NetRxBps.Int64, &s.NetTxBps.Int64
		}
	}
	return res
}

// listResponse is the body of lists without pagination.
type listResponse[T any] struct {
	Items []T `json:"items"`
}

func (a *API) listServers(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	filter := service.ServerFilter{Name: httpx.Trim(query.Get("q")), Health: service.Health(query.Get("health"))}
	if !validSearch(filter.Name) || (filter.Health != "" && !filter.Health.Valid()) {
		httpx.WriteError(w, r, apperr.ErrBadRequest)
		return
	}
	servers, err := a.servers.List(r.Context(), principal(r).User.ID, filter)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]serverResponse, 0, len(servers))
	for _, s := range servers {
		items = append(items, newServerResponse(s, a.clk.Now()))
	}
	httpx.JSON(w, http.StatusOK, listResponse[serverResponse]{Items: items})
}

func (a *API) createServer(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name        string `json:"name"`
		Description string `json:"description"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	req.Name, req.Description = httpx.Trim(req.Name), httpx.Trim(req.Description)
	v := httpx.NewValidator()
	v.ServerName("name", req.Name)
	v.Description("description", req.Description)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	server, err := a.servers.Create(r.Context(), a.actor(r), req.Name, req.Description)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusCreated, newServerResponse(server, a.clk.Now()))
}

func (a *API) getServer(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	server, err := a.servers.Get(r.Context(), principal(r).User.ID, id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServerResponse(server, a.clk.Now()))
}

func (a *API) updateServer(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Name        httpx.Optional[string] `json:"name"`
		Description httpx.Optional[string] `json:"description"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	patch := service.ServerPatch{Name: trimmedField(req.Name), Description: trimmedField(req.Description)}
	v := httpx.NewValidator()
	if patch.Name != nil {
		v.ServerName("name", *patch.Name)
	}
	if patch.Description != nil {
		v.Description("description", *patch.Description)
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	server, err := a.servers.Update(r.Context(), a.actor(r), id, patch)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServerResponse(server, a.clk.Now()))
}

func (a *API) deleteServer(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.servers.Delete(r.Context(), a.actor(r), id); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

// trimmedField returns nil for a missing field and the empty string for null, which
// clears an optional text and fails validation of a required one.
func trimmedField(f httpx.Optional[string]) *string {
	if !f.Set {
		return nil
	}
	value := ""
	if f.Value != nil {
		value = httpx.Trim(*f.Value)
	}
	return &value
}

// validSearch reports whether PostgreSQL accepts q as text. Unlike JSON bodies,
// query strings can carry invalid UTF-8.
func validSearch(q string) bool {
	return utf8.ValidString(q) && !strings.ContainsRune(q, 0)
}

func textPtr(t pgtype.Text) *string {
	if !t.Valid {
		return nil
	}
	return &t.String
}

// utcPtr normalizes t, because pgx returns the process's local zone.
func utcPtr(t *time.Time) *time.Time {
	if t == nil {
		return nil
	}
	utc := t.UTC()
	return &utc
}
