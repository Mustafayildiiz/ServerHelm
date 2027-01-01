package authz

import (
	"bytes"
	"context"
	"fmt"
	"maps"
	"slices"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

// configurable lists what can be switched on and off for each member, in the order of
// the API. The other permissions belong to every member or only to the owner.
var configurable = []Permission{
	ServiceStart, ServiceStop, ServiceRestart, LogsRead,
	AlertAck, AlertManage, CommandHistory, ReportView, AuditRead, MemberManage,
}

// grantCodes lists everything that Grants can hold. TerminalOpen has a field of its own in
// the API, because older apps cannot read a code that they do not know.
var grantCodes = append(slices.Clone(configurable), TerminalOpen)

// presetRoles are the roles a member can be given.
var presetRoles = []Role{RoleAdmin, RoleOperator, RoleViewer}

// Configurable returns the permissions that the API lists for a member, in its order.
// Grants can also hold TerminalOpen.
func Configurable() []Permission {
	return slices.Clone(configurable)
}

// PerService reports whether p can be given for selected services.
func (p Permission) PerService() bool {
	return slices.Contains(servicePermissions, p)
}

// Scope says where a permission applies: on all services, which for permissions that
// are not about services means on the server, or on selected services.
type Scope struct {
	All      bool
	Services []uuid.UUID // sorted, and empty if All
}

// AllServices is the widest scope. It includes services that are added later.
func AllServices() Scope {
	return Scope{All: true}
}

// SelectedServices returns the scope of the given services.
func SelectedServices(ids []uuid.UUID) Scope {
	ids = slices.Clone(ids)
	slices.SortFunc(ids, func(a, b uuid.UUID) int { return bytes.Compare(a[:], b[:]) })
	return Scope{Services: slices.Compact(ids)}
}

// None reports whether the scope is empty.
func (s Scope) None() bool {
	return !s.All && len(s.Services) == 0
}

// Covers reports whether the scope includes the service.
func (s Scope) Covers(serviceID uuid.UUID) bool {
	return s.All || slices.Contains(s.Services, serviceID)
}

// Equal reports whether both scopes are the same.
func (s Scope) Equal(other Scope) bool {
	return s.All == other.All && slices.Equal(s.Services, other.Services)
}

func (s Scope) within(limit Scope) bool {
	if s.All {
		return limit.All
	}
	return !slices.ContainsFunc(s.Services, func(id uuid.UUID) bool { return !limit.Covers(id) })
}

// Grants is a set of configurable permissions. One that is missing has no scope.
type Grants map[Permission]Scope

// Equal reports whether both sets give the same.
func (g Grants) Equal(other Grants) bool {
	return g.Within(other) && other.Within(g)
}

// Within reports whether g gives nothing that limit does not give.
func (g Grants) Within(limit Grants) bool {
	for permission, scope := range g {
		if !scope.within(limit[permission]) {
			return false
		}
	}
	return true
}

func everything() Grants {
	g := Grants{}
	for _, permission := range grantCodes {
		g[permission] = AllServices()
	}
	return g
}

func serverWide(codes []string) Grants {
	g := Grants{}
	for _, permission := range grantCodes {
		if slices.Contains(codes, string(permission)) {
			g[permission] = AllServices()
		}
	}
	if !g[MemberManage].All { // a terminal is never given without it
		delete(g, TerminalOpen)
	}
	return g
}

// grantable is what a member who holds g may give to others. It never contains
// MemberManage or TerminalOpen, except for the owner. As a member's own set and that of everyone else who
// manages members contain it, they are out of reach.
func (m Membership) grantable(g Grants) Grants {
	switch {
	case m.Role == RoleOwner:
		return everything()
	case !m.allowed(MemberManage, nil):
		return Grants{}
	}
	g = maps.Clone(g)
	delete(g, MemberManage)
	delete(g, TerminalOpen)
	return g
}

// Presets holds what each role except the owner switches on.
type Presets map[Role]Grants

// Presets loads the presets.
func (a *Authorizer) Presets(ctx context.Context) (Presets, error) {
	rows, err := a.q.ListRolePermissionMatrix(ctx)
	if err != nil {
		return nil, fmt.Errorf("load presets: %w", err)
	}
	codes := map[Role][]string{}
	for _, row := range rows {
		codes[Role(row.RoleName)] = append(codes[Role(row.RoleName)], row.PermissionCode)
	}
	presets := Presets{}
	for _, role := range presetRoles {
		presets[role] = serverWide(codes[role])
	}
	return presets, nil
}

// Assignable returns the roles that the member may give to others.
func (p Presets) Assignable(m Membership) []Role {
	out := []Role{}
	if !m.allowed(MemberManage, nil) {
		return out
	}
	// A preset is never about selected services, so those of the member do not matter.
	limit := m.grantable(serverWide(m.permissions))
	for _, role := range presetRoles {
		if p[role].Within(limit) {
			out = append(out, role)
		}
	}
	return out
}

// Customized reports whether a member with this role holds something else than its preset.
func (p Presets) Customized(role Role, g Grants) bool {
	return role != RoleOwner && !g.Equal(p[role])
}

// Manager is a member together with everything that limits what they may do to others.
type Manager struct {
	Membership
	Presets Presets
	// Grantable is the most this member may give to anyone.
	Grantable  Grants
	Assignable []Role
}

// Manager returns the user as someone who changes other members, or apperr.ErrNotFound.
// Someone without MemberManage may give nothing and edit nobody.
func (a *Authorizer) Manager(ctx context.Context, userID, serverID uuid.UUID) (Manager, error) {
	m, err := a.Membership(ctx, userID, serverID)
	if err != nil {
		return Manager{}, err
	}
	grants, err := a.MemberGrants(ctx, serverID, &userID)
	if err != nil {
		return Manager{}, err
	}
	own, ok := grants[userID]
	if !ok { // removed in between
		return Manager{}, apperr.ErrNotFound
	}
	presets, err := a.Presets(ctx)
	if err != nil {
		return Manager{}, err
	}
	return Manager{Membership: m, Presets: presets, Grantable: m.grantable(own), Assignable: presets.Assignable(m)}, nil
}

// MayAssign reports whether the manager may give role.
func (m Manager) MayAssign(role Role) bool {
	return slices.Contains(m.Assignable, role)
}

// MayEdit reports whether the manager may change or remove a member who has role and
// holds g. That is never true for the owner or the manager.
func (m Manager) MayEdit(role Role, g Grants) bool {
	return role != RoleOwner && m.allowed(MemberManage, nil) && g.Within(m.Grantable)
}

// MemberGrants returns what the members of a server hold, by user id. Without userID
// it returns every member.
func (a *Authorizer) MemberGrants(ctx context.Context, serverID uuid.UUID, userID *uuid.UUID) (map[uuid.UUID]Grants, error) {
	rows, err := a.q.ListMemberGrants(ctx, repository.ListMemberGrantsParams{ServerID: serverID, UserID: userID})
	if err != nil {
		return nil, fmt.Errorf("load member permissions: %w", err)
	}
	out := make(map[uuid.UUID]Grants, len(rows))
	for _, row := range rows {
		if Role(row.Role) == RoleOwner {
			out[row.UserID] = everything()
			continue
		}
		g := serverWide(row.Permissions)
		for permission, ids := range map[Permission][]uuid.UUID{
			ServiceStart: row.StartServices, ServiceStop: row.StopServices,
			ServiceRestart: row.RestartServices, LogsRead: row.LogsServices,
		} {
			if !g[permission].All && len(ids) > 0 {
				g[permission] = SelectedServices(ids)
			}
		}
		out[row.UserID] = g
	}
	return out, nil
}
