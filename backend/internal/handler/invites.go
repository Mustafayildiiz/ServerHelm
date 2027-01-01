package handler

import (
	"net/http"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

func (a *API) inviteRoutes() []Route {
	codeLimit := a.limitByUser(10, time.Minute) // one limit for both routes that take a code
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/invites", Access: AccessVerified, Handler: a.listInvites},
		{Method: http.MethodPost, Path: "/api/v1/servers/{id}/invites", Access: AccessVerified, Handler: a.createInvite},
		{Method: http.MethodDelete, Path: "/api/v1/servers/{id}/invites/{invite_id}", Access: AccessVerified, Handler: a.revokeInvite},
		{Method: http.MethodPost, Path: "/api/v1/invites/preview", Access: AccessVerified, UserLimit: codeLimit, Handler: a.previewInvite},
		{Method: http.MethodPost, Path: "/api/v1/invites/accept", Access: AccessVerified, UserLimit: codeLimit, Handler: a.acceptInvite},
	}
}

// userRef names a user inside another object.
type userRef struct {
	ID          uuid.UUID `json:"id"`
	DisplayName string    `json:"display_name"`
}

type inviteResponse struct {
	ID        uuid.UUID `json:"id"`
	Role      string    `json:"role"`
	ExpiresAt time.Time `json:"expires_at"`
	MaxUses   int32     `json:"max_uses"`
	UsedCount int32     `json:"used_count"`
	CreatedBy userRef   `json:"created_by"`
	CreatedAt time.Time `json:"created_at"`
}

func newInviteResponse(i repository.ListUsableInvitesRow) inviteResponse {
	return inviteResponse{
		ID:        i.ID,
		Role:      i.Role,
		ExpiresAt: i.ExpiresAt.UTC(),
		MaxUses:   i.MaxUses,
		UsedCount: i.UsedCount,
		CreatedBy: userRef{ID: i.CreatedBy, DisplayName: i.CreatedByName},
		CreatedAt: i.CreatedAt.UTC(),
	}
}

func (a *API) listInvites(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	invites, err := a.members.ListInvites(r.Context(), principal(r).User.ID, id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]inviteResponse, 0, len(invites))
	for _, i := range invites {
		items = append(items, newInviteResponse(i))
	}
	httpx.JSON(w, http.StatusOK, listResponse[inviteResponse]{Items: items})
}

func (a *API) createInvite(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	// The defaults of docs/moduller/rol-yonetimi.md stay when a field is missing.
	req := struct {
		Role          authz.Role `json:"role"`
		ExpiresInDays int        `json:"expires_in_days"`
		MaxUses       int        `json:"max_uses"`
	}{ExpiresInDays: 7, MaxUses: 1}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	validateRole(v, req.Role)
	v.ExpiresInDays("expires_in_days", req.ExpiresInDays)
	v.MaxUses("max_uses", req.MaxUses)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	invite, err := a.members.CreateInvite(r.Context(), a.actor(r), id, service.InviteOptions{
		Role: req.Role, ExpiresInDays: req.ExpiresInDays, MaxUses: req.MaxUses,
	})
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	httpx.JSON(w, http.StatusCreated, struct {
		inviteResponse
		Code string `json:"code"`
		URL  string `json:"url"`
	}{newInviteResponse(invite.ListUsableInvitesRow), invite.Code, invite.URL})
}

func (a *API) revokeInvite(w http.ResponseWriter, r *http.Request) {
	serverID, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	inviteID, err := httpx.ParseUUID(r.PathValue("invite_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.members.RevokeInvite(r.Context(), a.actor(r), serverID, inviteID); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

// inviteCode is the body of both routes below. The code travels in the body only, so
// that it never reaches an access log.
type inviteCode struct {
	Code string `json:"code"`
}

func (a *API) previewInvite(w http.ResponseWriter, r *http.Request) {
	var req inviteCode
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	preview, err := a.members.PreviewInvite(r.Context(), principal(r).User.ID, req.Code)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, struct {
		ServerName    string    `json:"server_name"`
		Role          string    `json:"role"`
		InvitedBy     userRef   `json:"invited_by"`
		ExpiresAt     time.Time `json:"expires_at"`
		AlreadyMember bool      `json:"already_member"`
	}{
		ServerName:    preview.ServerName,
		Role:          preview.Role,
		InvitedBy:     userRef{ID: preview.CreatedBy, DisplayName: preview.CreatedByName},
		ExpiresAt:     preview.ExpiresAt.UTC(),
		AlreadyMember: preview.AlreadyMember,
	})
}

func (a *API) acceptInvite(w http.ResponseWriter, r *http.Request) {
	var req inviteCode
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	server, err := a.members.AcceptInvite(r.Context(), a.actor(r), req.Code)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServerResponse(server, a.clk.Now()))
}
