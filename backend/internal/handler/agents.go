package handler

import (
	"context"
	"encoding/json"
	"net/http"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

// agentRoutes lists the /agent/v1 endpoints.
func (a *API) agentRoutes() []Route {
	return []Route{
		{Method: http.MethodPost, Path: "/agent/v1/pair/start", Access: AccessPublic, Limit: a.limitByIP(10, time.Hour), Handler: a.startPairing},
		{Method: http.MethodGet, Path: "/agent/v1/pair/status", Access: AccessPairing, Handler: a.pairingStatus},
		{Method: http.MethodPost, Path: "/agent/v1/heartbeat", Access: AccessAgent, Handler: a.heartbeat},
		{Method: http.MethodPost, Path: "/agent/v1/metrics", Access: AccessAgent, Handler: a.ingestMetrics},
		{Method: http.MethodPut, Path: "/agent/v1/services", Access: AccessAgent, Handler: a.syncServices},
		{Method: http.MethodGet, Path: "/agent/v1/commands/poll", Access: AccessAgent, Handler: a.pollCommands},
		{Method: http.MethodPost, Path: "/agent/v1/commands/{command_id}/ack", Access: AccessAgent, Handler: a.ackCommand},
		{Method: http.MethodPost, Path: "/agent/v1/commands/{command_id}/result", Access: AccessAgent, Handler: a.finishCommand},
	}
}

type agentKey struct{}

// requireAgent authenticates the agent key. User tokens are rejected.
func (a *API) requireAgent(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		agent, err := a.agents.Authenticate(r.Context(), bearerToken(r))
		if err != nil {
			httpx.WriteError(w, r, err)
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), agentKey{}, agent)))
	})
}

// agentPrincipal returns the caller stored by requireAgent.
func agentPrincipal(r *http.Request) service.AgentPrincipal {
	agent, _ := r.Context().Value(agentKey{}).(service.AgentPrincipal)
	return agent
}

func (a *API) startPairing(w http.ResponseWriter, r *http.Request) {
	// os_info is part of the body too, but only heartbeats store it.
	var req struct {
		Version string `json:"version"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	pairing, err := a.agents.StartPairing(r.Context(), req.Version)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	httpx.JSON(w, http.StatusCreated, struct {
		Code          string    `json:"code"`
		PairingSecret string    `json:"pairing_secret"`
		ExpiresAt     time.Time `json:"expires_at"`
	}{pairing.Code, pairing.Secret, pairing.ExpiresAt})
}

func (a *API) pairingStatus(w http.ResponseWriter, r *http.Request) {
	status, err := a.agents.PairingStatus(r.Context(), bearerToken(r))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	httpx.JSON(w, http.StatusOK, struct {
		Status     service.PairingState `json:"status"`
		AgentToken string               `json:"agent_token,omitempty"`
		ServerName string               `json:"server_name,omitempty"`
	}{status.State, status.Key, status.ServerName})
}

func (a *API) heartbeat(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Version  string          `json:"version"`
		OSInfo   string          `json:"os_info"`
		BootedAt *time.Time      `json:"booted_at"`
		System   json.RawMessage `json:"system"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	now, err := a.agents.Heartbeat(r.Context(), agentPrincipal(r), service.Heartbeat{
		Version: req.Version, OSInfo: req.OSInfo, BootedAt: req.BootedAt, System: req.System,
	})
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, struct {
		ServerTime time.Time `json:"server_time"`
	}{now})
}

func (a *API) pairServer(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Code string `json:"code"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	server, err := a.agents.Pair(r.Context(), a.actor(r), id, req.Code)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServerResponse(server, a.clk.Now()))
}

func (a *API) revokeAgent(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	server, err := a.agents.Revoke(r.Context(), a.actor(r), id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServerResponse(server, a.clk.Now()))
}
