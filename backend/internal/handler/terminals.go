package handler

import (
	"context"
	"net/http"
	"time"

	"github.com/coder/websocket"
	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
)

func (a *API) terminalRoutes() []Route {
	return []Route{
		{Method: http.MethodPost, Path: "/api/v1/servers/{id}/terminal", Access: AccessVerified, Handler: a.openTerminal},
		{Method: http.MethodGet, Path: "/api/v1/terminal/{session_id}/stream", Access: AccessVerified, Handler: a.userTerminal},
	}
}

func (a *API) terminalAgentRoutes() []Route {
	return []Route{
		{Method: http.MethodPost, Path: "/agent/v1/terminal/enable", Access: AccessAgent, Handler: a.enableTerminal},
		{Method: http.MethodPost, Path: "/agent/v1/terminal/disable", Access: AccessAgent, Handler: a.disableTerminal},
		{Method: http.MethodGet, Path: "/agent/v1/terminal/poll", Access: AccessTerminal, Handler: a.pollTerminal},
		{Method: http.MethodGet, Path: "/agent/v1/terminal/{session_id}/stream", Access: AccessTerminal, Handler: a.hostTerminal},
	}
}

// requireTerminal authenticates the key of a terminal program. Agent keys and user
// tokens are rejected.
func (a *API) requireTerminal(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		agent, err := a.terminals.Authenticate(r.Context(), bearerToken(r))
		if err != nil {
			httpx.WriteError(w, r, err)
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), agentKey{}, agent)))
	})
}

func (a *API) openTerminal(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Password string `json:"password"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	session, err := a.terminals.Open(r.Context(), a.actor(r), principal(r), id, req.Password)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusCreated, struct {
		SessionID uuid.UUID `json:"session_id"`
		ExpiresAt time.Time `json:"expires_at"`
	}{session.ID, session.ExpiresAt})
}

func (a *API) enableTerminal(w http.ResponseWriter, r *http.Request) {
	key, err := a.terminals.Enable(r.Context(), agentPrincipal(r))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	httpx.JSON(w, http.StatusCreated, struct {
		TerminalToken string `json:"terminal_token"`
	}{key})
}

func (a *API) disableTerminal(w http.ResponseWriter, r *http.Request) {
	if err := a.terminals.Disable(r.Context(), agentPrincipal(r)); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) pollTerminal(w http.ResponseWriter, r *http.Request) {
	ids, err := a.terminals.Poll(r.Context(), bearerToken(r), agentPrincipal(r))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	type session struct {
		ID uuid.UUID `json:"id"`
	}
	sessions := make([]session, 0, len(ids))
	for _, id := range ids {
		sessions = append(sessions, session{id})
	}
	httpx.JSON(w, http.StatusOK, struct {
		Sessions []session `json:"sessions"`
	}{sessions})
}

func (a *API) userTerminal(w http.ResponseWriter, r *http.Request) {
	a.stream(w, r, func(id uuid.UUID, accept func() (*websocket.Conn, error)) error {
		return a.terminals.JoinUser(principal(r).User.ID, id, accept)
	})
}

func (a *API) hostTerminal(w http.ResponseWriter, r *http.Request) {
	a.stream(w, r, func(id uuid.UUID, accept func() (*websocket.Conn, error)) error {
		return a.terminals.JoinHost(agentPrincipal(r), id, accept)
	})
}

// stream turns the request into a WebSocket for join, which returns at the end of the
// session.
func (a *API) stream(w http.ResponseWriter, r *http.Request, join func(uuid.UUID, func() (*websocket.Conn, error)) error) {
	id, err := httpx.ParseUUID(r.PathValue("session_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	accepted := false
	err = join(id, func() (*websocket.Conn, error) {
		accepted = true // from here on Accept answers, also when it fails
		return websocket.Accept(w, r, nil)
	})
	if err != nil && !accepted {
		httpx.WriteError(w, r, err)
	}
}
