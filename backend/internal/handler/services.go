package handler

import (
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

func (a *API) serviceRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/services", Access: AccessVerified, Handler: a.listServices},
		{Method: http.MethodGet, Path: "/api/v1/services/{service_id}", Access: AccessVerified, Handler: a.getService},
	}
}

type serviceResponse struct {
	ID            uuid.UUID              `json:"id"`
	ServerID      uuid.UUID              `json:"server_id"`
	Name          string                 `json:"name"`
	Kind          string                 `json:"kind"`
	Image         string                 `json:"image"`
	MemLimitBytes *int64                 `json:"mem_limit_bytes"`
	GroupName     *string                `json:"group_name"`
	Status        string                 `json:"status"`
	LastSeenAt    time.Time              `json:"last_seen_at"`
	Capabilities  []authz.Permission     `json:"capabilities"`
	ActiveCommand *activeCommandResponse `json:"active_command"`
}

type activeCommandResponse struct {
	ID     uuid.UUID `json:"id"`
	Action string    `json:"action"`
	Status string    `json:"status"`
}

func newServiceResponse(s service.ManagedService) serviceResponse {
	res := serviceResponse{
		ID:           s.ID,
		ServerID:     s.ServerID,
		Name:         s.Name,
		Kind:         s.Kind,
		Image:        s.Image,
		Status:       s.Status,
		LastSeenAt:   s.LastSeenAt.UTC(),
		Capabilities: s.Capabilities,
	}
	if s.MemLimitBytes.Valid {
		res.MemLimitBytes = &s.MemLimitBytes.Int64
	}
	if s.GroupName.Valid {
		res.GroupName = &s.GroupName.String
	}
	if s.CommandID != nil {
		res.ActiveCommand = &activeCommandResponse{ID: *s.CommandID, Action: s.CommandAction.String, Status: s.CommandStatus.String}
	}
	return res
}

func (a *API) listServices(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	query := r.URL.Query()
	filter := service.ServicesFilter{
		Name: httpx.Trim(query.Get("q")), Status: service.RunState(query.Get("status")), Kind: service.Kind(query.Get("kind")),
	}
	if !validSearch(filter.Name) || (filter.Status != "" && !filter.Status.Valid()) || (filter.Kind != "" && !filter.Kind.Valid()) {
		httpx.WriteError(w, r, apperr.ErrBadRequest)
		return
	}
	services, err := a.services.List(r.Context(), principal(r).User.ID, id, filter)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]serviceResponse, 0, len(services))
	for _, s := range services {
		items = append(items, newServiceResponse(s))
	}
	httpx.JSON(w, http.StatusOK, listResponse[serviceResponse]{Items: items})
}

func (a *API) getService(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("service_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	found, err := a.services.Get(r.Context(), principal(r).User.ID, id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServiceResponse(found))
}

func (a *API) syncServices(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Services []struct {
			ExternalRef   string           `json:"external_ref"`
			Name          string           `json:"name"`
			Kind          service.Kind     `json:"kind"`
			Image         string           `json:"image"`
			MemLimitBytes *int64           `json:"mem_limit_bytes"`
			GroupName     *string          `json:"group_name"`
			Status        service.RunState `json:"status"`
		} `json:"services"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	// A missing list must not pass for an empty one, which removes every service.
	if req.Services == nil {
		v.Add("services", invalidValue)
	}
	reported := make([]service.ReportedService, 0, len(req.Services))
	seen := make(map[string]bool, len(req.Services))
	for _, s := range req.Services {
		if s.ExternalRef == "" || strings.ContainsRune(s.ExternalRef, 0) || seen[s.ExternalRef] || !s.Kind.Valid() ||
			!s.Status.Valid() || s.Status == service.StateMissing || (s.MemLimitBytes != nil && *s.MemLimitBytes < 0) {
			v.Add("services", invalidValue)
		}
		seen[s.ExternalRef] = true
		reported = append(reported, service.ReportedService(s))
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.services.Sync(r.Context(), agentPrincipal(r), reported); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}
