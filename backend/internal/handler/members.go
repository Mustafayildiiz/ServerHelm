package handler

import (
	"net/http"
	"slices"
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
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/members/{user_id}/permissions", Access: AccessVerified, Handler: a.memberPermissions},
		{Method: http.MethodPut, Path: "/api/v1/servers/{id}/members/{user_id}/permissions", Access: AccessVerified, Handler: a.setMemberPermissions},
		// For app versions from before permissions were set per member.
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/members/{user_id}/service-permissions", Access: AccessVerified, Handler: a.listServicePermissions},
		{Method: http.MethodPut, Path: "/api/v1/servers/{id}/members/{user_id}/service-permissions", Access: AccessVerified, Handler: a.setServicePermissions},
	}
}

type memberResponse struct {
	UserID                uuid.UUID `json:"user_id"`
	DisplayName           string    `json:"display_name"`
	Email                 string    `json:"email"`
	Role                  string    `json:"role"`
	Customized            bool      `json:"customized"`
	PermittedServiceCount int       `json:"permitted_service_count"`
	CanEdit               bool      `json:"can_edit"`
	JoinedAt              time.Time `json:"joined_at"`
}

func newMemberResponse(m service.Member) memberResponse {
	return memberResponse{
		UserID:                m.UserID,
		DisplayName:           m.DisplayName,
		Email:                 m.Email,
		Role:                  m.Role,
		Customized:            m.Customized,
		PermittedServiceCount: m.PermittedServiceCount,
		CanEdit:               m.CanEdit,
		JoinedAt:              m.JoinedAt.UTC(),
	}
}

// permissionGrant is one configurable permission in requests and responses.
type permissionGrant struct {
	Code       authz.Permission `json:"code"`
	Scope      string           `json:"scope"`
	ServiceIDs []uuid.UUID      `json:"service_ids"`
}

// Scopes of a permissionGrant.
const (
	scopeNone     = "none"
	scopeServices = "services"
	scopeAll      = "all"
)

// newPermissionGrants lists every configurable permission, also those not held.
func newPermissionGrants(grants authz.Grants) []permissionGrant {
	out := []permissionGrant{}
	for _, code := range authz.Configurable() {
		g := permissionGrant{Code: code, Scope: scopeNone, ServiceIDs: []uuid.UUID{}}
		switch scope := grants[code]; {
		case scope.All:
			g.Scope = scopeAll
		case !scope.None():
			g.Scope, g.ServiceIDs = scopeServices, scope.Services
		}
		out = append(out, g)
	}
	return out
}

// parseGrants reports false if the list names something that cannot be given like that.
// Whether the services exist and who may give what is up to the service.
func parseGrants(list []permissionGrant) (authz.Grants, bool) {
	if list == nil { // must not pass for an empty list, which takes everything away
		return nil, false
	}
	grants := authz.Grants{}
	seen := map[authz.Permission]bool{}
	for _, g := range list {
		if seen[g.Code] || !slices.Contains(authz.Configurable(), g.Code) {
			return nil, false
		}
		seen[g.Code] = true
		switch {
		case g.Scope == scopeNone:
		case g.Scope == scopeAll:
			grants[g.Code] = authz.AllServices()
		case g.Scope == scopeServices && g.Code.PerService():
			if len(g.ServiceIDs) > 0 {
				grants[g.Code] = authz.SelectedServices(g.ServiceIDs)
			}
		default:
			return nil, false
		}
	}
	return grants, true
}

type presetResponse struct {
	Role        authz.Role         `json:"role"`
	Assignable  bool               `json:"assignable"`
	Permissions []authz.Permission `json:"permissions"`
}

type namedService struct {
	ID   uuid.UUID `json:"id"`
	Name string    `json:"name"`
}

// terminalGrant is apart from the grants, because older apps send back every code they get.
type terminalGrant struct {
	Allowed   bool `json:"allowed"`
	CanChange bool `json:"can_change"`
}

type memberPermissionsResponse struct {
	Member    memberResponse    `json:"member"`
	Grants    []permissionGrant `json:"grants"`
	Grantable []permissionGrant `json:"grantable"`
	Terminal  terminalGrant     `json:"terminal"`
	Presets   []presetResponse  `json:"presets"`
	Services  []namedService    `json:"services"`
}

func newMemberPermissionsResponse(p service.MemberPermissions) memberPermissionsResponse {
	res := memberPermissionsResponse{
		Member: newMemberResponse(p.Member), Grants: newPermissionGrants(p.Grants), Grantable: newPermissionGrants(p.Grantable),
		Terminal: terminalGrant{Allowed: p.Grants[authz.TerminalOpen].All, CanChange: p.Grantable[authz.TerminalOpen].All},
		Presets:  []presetResponse{}, Services: []namedService{},
	}
	for _, role := range []authz.Role{authz.RoleAdmin, authz.RoleOperator, authz.RoleViewer} {
		preset := presetResponse{Role: role, Assignable: slices.Contains(p.Assignable, role), Permissions: []authz.Permission{}}
		for _, code := range authz.Configurable() {
			if p.Presets[role][code].All {
				preset.Permissions = append(preset.Permissions, code)
			}
		}
		res.Presets = append(res.Presets, preset)
	}
	for _, s := range p.Services {
		res.Services = append(res.Services, namedService{ID: s.ID, Name: s.Name})
	}
	return res
}

type servicePermissionResponse struct {
	ServiceID   uuid.UUID `json:"service_id"`
	ServiceName string    `json:"service_name"`
	service.PermissionFlags
}

func newServicePermissionsResponse(permissions []service.MemberServiceFlags) listResponse[servicePermissionResponse] {
	items := make([]servicePermissionResponse, 0, len(permissions))
	for _, p := range permissions {
		items = append(items, servicePermissionResponse{ServiceID: p.ServiceID, ServiceName: p.ServiceName, PermissionFlags: p.Flags})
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

func (a *API) memberPermissions(w http.ResponseWriter, r *http.Request) {
	serverID, userID, err := memberPath(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	permissions, err := a.members.Permissions(r.Context(), principal(r).User.ID, serverID, userID)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newMemberPermissionsResponse(permissions))
}

func (a *API) setMemberPermissions(w http.ResponseWriter, r *http.Request) {
	serverID, userID, err := memberPath(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Role     authz.Role        `json:"role"`
		Grants   []permissionGrant `json:"grants"`
		Terminal *bool             `json:"terminal"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	if !req.Role.Valid() || req.Role == authz.RoleOwner {
		v.Add("role", invalidValue)
	}
	grants, ok := parseGrants(req.Grants)
	if !ok {
		v.Add("grants", "Yetki listesi geçersiz.")
	}
	if ok && req.Terminal != nil && *req.Terminal && !grants[authz.MemberManage].All {
		v.Add("terminal", "Terminal yalnızca üyeleri yönetebilen kişiye açılır.")
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	permissions, err := a.members.SetPermissions(r.Context(), a.actor(r), serverID, userID, req.Role, grants, req.Terminal)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newMemberPermissionsResponse(permissions))
}

func (a *API) listServicePermissions(w http.ResponseWriter, r *http.Request) {
	serverID, userID, err := memberPath(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	permissions, err := a.members.ServiceFlags(r.Context(), principal(r).User.ID, serverID, userID)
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
			service.PermissionFlags
		} `json:"items"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	flags := make(map[uuid.UUID]service.PermissionFlags, len(req.Items))
	for _, item := range req.Items {
		flags[item.ServiceID] = item.PermissionFlags
	}
	v := httpx.NewValidator()
	// A missing list must not pass for an empty one, which removes every permission.
	if req.Items == nil || len(flags) != len(req.Items) {
		v.Add("items", invalidValue)
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	permissions, err := a.members.SetServiceFlags(r.Context(), a.actor(r), serverID, userID, flags)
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
