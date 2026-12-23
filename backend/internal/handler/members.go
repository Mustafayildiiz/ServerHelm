package handler

import (
	"net/http"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

const invalidValue = "Geçersiz değer."

func (a *API) memberRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/members", Access: AccessVerified, Handler: a.listMembers},
		{Method: http.MethodPatch, Path: "/api/v1/servers/{id}/members/{user_id}", Access: AccessVerified, Handler: a.changeMemberRole},
		{Method: http.MethodDelete, Path: "/api/v1/servers/{id}/members/{user_id}", Access: AccessVerified, Handler: a.removeMember},
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/members/{user_id}/service-permissions", Access: AccessVerified, Handler: a.listServicePermissions},
		{Method: http.MethodPut, Path: "/api/v1/servers/{id}/members/{user_id}/service-permissions", Access: AccessVerified, Handler: a.setServicePermissions},
	}
}

type memberResponse struct {
	UserID                uuid.UUID `json:"user_id"`
	DisplayName           string    `json:"display_name"`
	Email                 string    `json:"email"`
	Role                  string    `json:"role"`
	PermittedServiceCount int64     `json:"permitted_service_count"`
	CanEdit               bool      `json:"can_edit"`
	JoinedAt              time.Time `json:"joined_at"`
}

func newMemberResponse(m service.Member) memberResponse {
	return memberResponse{
		UserID:                m.UserID,
		DisplayName:           m.DisplayName,
		Email:                 m.Email,
		Role:                  m.Role,
		PermittedServiceCount: m.PermittedServiceCount,
		CanEdit:               m.CanEdit,
		JoinedAt:              m.JoinedAt.UTC(),
	}
}

type servicePermissionResponse struct {
	ServiceID   uuid.UUID `json:"service_id"`
	ServiceName string    `json:"service_name"`
	service.Grant
}

func newServicePermissionsResponse(permissions []service.MemberGrant) listResponse[servicePermissionResponse] {
	items := make([]servicePermissionResponse, 0, len(permissions))
	for _, p := range permissions {
		items = append(items, servicePermissionResponse{ServiceID: p.ServiceID, ServiceName: p.ServiceName, Grant: p.Grant})
	}
	return listResponse[servicePermissionResponse]{Items: items}
}

// memberPath reads the two ids of a member route.
func memberPath(r *http.Request) (serverID, userID uuid.UUID, err error) {
	if serverID, err = httpx.ParseUUID(r.PathValue("id")); err != nil {
		return uuid.Nil, uuid.Nil, err
	}
	userID, err = httpx.ParseUUID(r.PathValue("user_id"))
	return serverID, userID, err
}

func (a *API) listMembers(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	members, err := a.members.List(r.Context(), principal(r).User.ID, id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]memberResponse, 0, len(members))
	for _, m := range members {
		items = append(items, newMemberResponse(m))
	}
	httpx.JSON(w, http.StatusOK, listResponse[memberResponse]{Items: items})
}

func (a *API) changeMemberRole(w http.ResponseWriter, r *http.Request) {
	serverID, userID, err := memberPath(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Role authz.Role `json:"role"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	validateRole(v, req.Role)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	member, err := a.members.ChangeRole(r.Context(), a.actor(r), serverID, userID, req.Role)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newMemberResponse(member))
}

func (a *API) removeMember(w http.ResponseWriter, r *http.Request) {
	serverID, userID, err := memberPath(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.members.Remove(r.Context(), a.actor(r), serverID, userID); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) listServicePermissions(w http.ResponseWriter, r *http.Request) {
	serverID, userID, err := memberPath(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	permissions, err := a.members.ServicePermissions(r.Context(), principal(r).User.ID, serverID, userID)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServicePermissionsResponse(permissions))
}

func (a *API) setServicePermissions(w http.ResponseWriter, r *http.Request) {
	serverID, userID, err := memberPath(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Items []struct {
			ServiceID uuid.UUID `json:"service_id"`
			service.Grant
		} `json:"items"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	grants := make(map[uuid.UUID]service.Grant, len(req.Items))
	for _, item := range req.Items {
		grants[item.ServiceID] = item.Grant
	}
	v := httpx.NewValidator()
	// A missing list must not pass for an empty one, which removes every permission.
	if req.Items == nil || len(grants) != len(req.Items) {
		v.Add("items", invalidValue)
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	permissions, err := a.members.SetServicePermissions(r.Context(), a.actor(r), serverID, userID, grants)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newServicePermissionsResponse(permissions))
}

// validateRole only checks that the role exists. Who may give it is up to the service.
func validateRole(v *httpx.Validator, role authz.Role) {
	if !role.Valid() {
		v.Add("role", invalidValue)
	}
}
