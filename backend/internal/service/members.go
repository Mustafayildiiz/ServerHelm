package service

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

const (
	auditMemberJoined             = "member.joined"
	auditMemberRemoved            = "member.removed"
	auditMemberRoleChanged        = "member.role_changed"
	auditMemberPermissionsChanged = "member.permissions_changed"
	auditTargetMember             = "member"
)

// MembersConfig lists the dependencies of Members.
type MembersConfig struct {
	Store         *repository.Store
	Clock         clock.Clock
	Codes         *token.CodeHasher
	PublicBaseURL string
}

// Members implements sharing a server: its members, their permissions and the invites.
type Members struct {
	store   *repository.Store
	clk     clock.Clock
	auth    *authz.Authorizer
	audit   *Audit
	codes   *token.CodeHasher
	baseURL string
}

// NewMembers validates cfg and returns a Members service.
func NewMembers(cfg MembersConfig) (*Members, error) {
	if cfg.PublicBaseURL == "" {
		return nil, errors.New("PUBLIC_BASE_URL is required")
	}
	return &Members{
		store:   cfg.Store,
		clk:     cfg.Clock,
		auth:    authz.New(cfg.Store),
		audit:   NewAudit(cfg.Store, cfg.Clock),
		codes:   cfg.Codes,
		baseURL: strings.TrimRight(cfg.PublicBaseURL, "/"),
	}, nil
}

// Member is a member as another member sees them.
type Member struct {
	repository.ListServerMembersRow
	Customized            bool // holds something else than the preset of the role
	PermittedServiceCount int  // services with at least one permission
	CanEdit               bool
}

// MemberPermissions is what a member may do, together with everything someone needs
// to change it.
type MemberPermissions struct {
	Member    Member
	Grants    authz.Grants
	Grantable authz.Grants // what the viewer may give this member
	Presets   authz.Presets
	// Assignable are the presets that the viewer may choose.
	Assignable []authz.Role
	Services   []repository.ListServiceNamesRow
}

// ServiceFlags is what a member may do with one service, for app versions from before
// permissions were set per member. The keys are those of requests and responses.
type ServiceFlags struct {
	CanStart   bool `json:"can_start"`
	CanStop    bool `json:"can_stop"`
	CanRestart bool `json:"can_restart"`
	CanLogs    bool `json:"can_logs"`
}

// MemberServiceFlags are a member's flags for a named service.
type MemberServiceFlags struct {
	ServiceID   uuid.UUID
	ServiceName string
	Flags       ServiceFlags
}

// target is a member that someone looks at or changes.
type target struct {
	repository.ListServerMembersRow
	grants authz.Grants
}

func (t target) role() authz.Role { return authz.Role(t.Role) }

// flags returns what g allows on one service.
func flags(g authz.Grants, serviceID uuid.UUID) ServiceFlags {
	return ServiceFlags{
		CanStart:   g[authz.ServiceStart].Covers(serviceID),
		CanStop:    g[authz.ServiceStop].Covers(serviceID),
		CanRestart: g[authz.ServiceRestart].Covers(serviceID),
		CanLogs:    g[authz.LogsRead].Covers(serviceID),
	}
}

func newMember(t target, viewer authz.Manager, services []repository.ListServiceNamesRow) Member {
	permitted := 0
	for _, s := range services {
		if flags(t.grants, s.ID) != (ServiceFlags{}) {
			permitted++
		}
	}
	return Member{
		ListServerMembersRow:  t.ListServerMembersRow,
		Customized:            viewer.Presets.Customized(t.role(), t.grants),
		PermittedServiceCount: permitted,
		CanEdit:               viewer.MayEdit(t.role(), t.grants),
	}
}

func newMemberPermissions(t target, viewer authz.Manager, services []repository.ListServiceNamesRow) MemberPermissions {
	p := MemberPermissions{
		Member: newMember(t, viewer, services), Grants: t.grants, Grantable: viewer.Grantable,
		Presets: viewer.Presets, Assignable: viewer.Assignable, Services: services,
	}
	if !p.Member.CanEdit {
		p.Grantable, p.Assignable = authz.Grants{}, nil
	}
	return p
}

// List returns the members of the server, highest role first.
func (m *Members) List(ctx context.Context, userID, serverID uuid.UUID) ([]Member, error) {
	viewer, err := m.viewer(ctx, userID, serverID)
	if err != nil {
		return nil, err
	}
	targets, err := loadTargets(ctx, m.store.Queries, serverID, nil)
	if err != nil {
		return nil, err
	}
	services, err := listServiceNames(ctx, m.store.Queries, serverID)
	if err != nil {
		return nil, err
	}
	out := make([]Member, 0, len(targets))
	for _, t := range targets {
		out = append(out, newMember(t, viewer, services))
	}
	return out, nil
}

// Permissions returns what a member may do. The owner's permissions are fixed.
func (m *Members) Permissions(ctx context.Context, actorID, serverID, userID uuid.UUID) (MemberPermissions, error) {
	viewer, err := m.viewer(ctx, actorID, serverID)
	if err != nil {
		return MemberPermissions{}, err
	}
	t, err := loadTarget(ctx, m.store.Queries, serverID, userID)
	if err != nil {
		return MemberPermissions{}, err
	}
	if t.role() == authz.RoleOwner {
		return MemberPermissions{}, apperr.New(apperr.CodeOwnerProtected)
	}
	services, err := listServiceNames(ctx, m.store.Queries, serverID)
	if err != nil {
		return MemberPermissions{}, err
	}
	return newMemberPermissions(t, viewer, services), nil
}

// SetPermissions replaces the preset and all permissions of a member. A service that is
// not on the server is a validation error.
func (m *Members) SetPermissions(ctx context.Context, actor Actor, serverID, userID uuid.UUID, role authz.Role, grants authz.Grants) (MemberPermissions, error) {
	var changed MemberPermissions
	err := m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Manager) error {
		t, err := editableMember(ctx, q, manager, userID)
		if err != nil {
			return err
		}
		services, err := listServiceNames(ctx, q, serverID)
		if err != nil {
			return err
		}
		for _, scope := range grants {
			for _, id := range scope.Services {
				if !slices.ContainsFunc(services, func(s repository.ListServiceNamesRow) bool { return s.ID == id }) {
					return apperr.Validation(map[string]string{"grants": "Yetki listesi geçersiz."})
				}
			}
		}
		if t, err = m.apply(ctx, q, actor, manager, t, role, grants, services); err != nil {
			return err
		}
		changed = newMemberPermissions(t, manager, services)
		return nil
	})
	if err != nil {
		return MemberPermissions{}, err
	}
	return changed, nil
}

// ChangeRole gives a member another preset with exactly its permissions. The role that
// a member already has changes nothing, not even customized permissions.
func (m *Members) ChangeRole(ctx context.Context, actor Actor, serverID, userID uuid.UUID, role authz.Role) (Member, error) {
	var changed Member
	err := m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Manager) error {
		t, err := editableMember(ctx, q, manager, userID)
		if err != nil {
			return err
		}
		services, err := listServiceNames(ctx, q, serverID)
		if err != nil {
			return err
		}
		if t.role() != role {
			if t, err = m.apply(ctx, q, actor, manager, t, role, manager.Presets[role], services); err != nil {
				return err
			}
		}
		changed = newMember(t, manager, services)
		return nil
	})
	if err != nil {
		return Member{}, err
	}
	return changed, nil
}

// apply is the only place that changes what a member may do. The caller has checked that
// the manager may edit them.
func (m *Members) apply(ctx context.Context, q *repository.Queries, actor Actor, manager authz.Manager, t target, role authz.Role, grants authz.Grants, services []repository.ListServiceNamesRow) (target, error) {
	roleChanged := t.role() != role
	if roleChanged && !manager.MayAssign(role) {
		return target{}, apperr.New(apperr.CodeRoleCeiling)
	}
	if !grants.Within(manager.Grantable) {
		return target{}, apperr.New(apperr.CodePermissionCeiling)
	}
	grantsChanged := !grants.Equal(t.grants)
	if !roleChanged && !grantsChanged {
		return t, nil
	}

	old := t
	if roleChanged {
		if err := q.SetServerMemberRole(ctx, repository.SetServerMemberRoleParams{ID: t.ID, Role: string(role)}); err != nil {
			return target{}, fmt.Errorf("change role: %w", err)
		}
		if err := m.recordMember(ctx, q, actor, manager.ServerID, t.UserID, auditMemberRoleChanged, map[string]any{
			"member_name": t.DisplayName, "old_role": t.Role, "new_role": role,
		}); err != nil {
			return target{}, err
		}
		t.Role = string(role)
	}
	if grantsChanged {
		if err := replaceGrants(ctx, q, t.ID, grants, services); err != nil {
			return target{}, err
		}
		t.grants = grants
	}
	if !roleChanged || manager.Presets.Customized(role, grants) {
		if err := m.recordMember(ctx, q, actor, manager.ServerID, t.UserID, auditMemberPermissionsChanged, map[string]any{
			"member_name": t.DisplayName, "role": role, "changes": grantChanges(old.grants, grants, services),
		}); err != nil {
			return target{}, err
		}
	}
	return t, m.revokeUnassignableInvites(ctx, q, actor, manager, t.UserID)
}

// revokeUnassignableInvites ends the invites of a member for presets that they may no
// longer give. What they gave to members stays.
func (m *Members) revokeUnassignableInvites(ctx context.Context, q *repository.Queries, actor Actor, manager authz.Manager, userID uuid.UUID) error {
	after, err := authz.New(q).Membership(ctx, userID, manager.ServerID)
	if err != nil {
		return err
	}
	assignable := manager.Presets.Assignable(after)
	roles := []string{}
	for role := range manager.Presets {
		if !slices.Contains(assignable, role) {
			roles = append(roles, string(role))
		}
	}
	return m.revokeInvites(ctx, q, actor, repository.RevokeInvitesParams{ServerID: manager.ServerID, CreatedBy: &userID, Roles: roles})
}

func replaceGrants(ctx context.Context, q *repository.Queries, memberID uuid.UUID, grants authz.Grants, services []repository.ListServiceNamesRow) error {
	if err := q.DeleteMemberPermissions(ctx, memberID); err != nil {
		return fmt.Errorf("delete member permissions: %w", err)
	}
	if err := q.DeleteServicePermissions(ctx, memberID); err != nil {
		return fmt.Errorf("delete service permissions: %w", err)
	}
	if err := createServerWideGrants(ctx, q, memberID, grants); err != nil {
		return err
	}
	selected := authz.Grants{}
	for permission, scope := range grants {
		if !scope.All {
			selected[permission] = scope
		}
	}
	for _, s := range services {
		f := flags(selected, s.ID)
		if f == (ServiceFlags{}) {
			continue
		}
		if err := q.CreateServicePermission(ctx, repository.CreateServicePermissionParams{
			ServerMemberID: memberID, ServiceID: s.ID,
			CanStart: f.CanStart, CanStop: f.CanStop, CanRestart: f.CanRestart, CanLogs: f.CanLogs,
		}); err != nil {
			return fmt.Errorf("create service permission: %w", err)
		}
	}
	return nil
}

func createServerWideGrants(ctx context.Context, q *repository.Queries, memberID uuid.UUID, grants authz.Grants) error {
	codes := []string{}
	for permission, scope := range grants {
		if scope.All {
			codes = append(codes, string(permission))
		}
	}
	if err := q.CreateMemberPermissions(ctx, repository.CreateMemberPermissionsParams{ServerMemberID: memberID, Codes: codes}); err != nil {
		return fmt.Errorf("create member permissions: %w", err)
	}
	return nil
}

// grantChanges describes the permissions that differ, for the audit log.
func grantChanges(before, after authz.Grants, services []repository.ListServiceNamesRow) map[string]any {
	describe := func(scope authz.Scope) any {
		switch {
		case scope.All:
			return "all"
		case scope.None():
			return "none"
		}
		names := []string{}
		for _, s := range services {
			if scope.Covers(s.ID) {
				names = append(names, s.Name)
			}
		}
		return names
	}
	changes := map[string]any{}
	for _, permission := range authz.Configurable() {
		if o, n := before[permission], after[permission]; !o.Equal(n) {
			changes[string(permission)] = map[string]any{"old": describe(o), "new": describe(n)}
		}
	}
	return changes
}

// Remove ends a membership together with the member's permissions, usable invites,
// notifications and notification preference for the server. Commands they already gave
// still run.
func (m *Members) Remove(ctx context.Context, actor Actor, serverID, userID uuid.UUID) error {
	return m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Manager) error {
		t, err := editableMember(ctx, q, manager, userID)
		if err != nil {
			return err
		}
		if err := m.recordMember(ctx, q, actor, serverID, userID, auditMemberRemoved, map[string]any{
			"member_name": t.DisplayName, "role": t.Role,
		}); err != nil {
			return err
		}
		if err := q.DeleteServerMember(ctx, t.ID); err != nil {
			return fmt.Errorf("delete member: %w", err)
		}
		if err := q.DeleteServerNotificationPreference(ctx, repository.DeleteServerNotificationPreferenceParams{
			UserID: userID, ServerID: serverID,
		}); err != nil {
			return fmt.Errorf("delete notification preference: %w", err)
		}
		// Hiding them would not last: they lose their server when it is deleted.
		if err := q.DeleteServerNotifications(ctx, repository.DeleteServerNotificationsParams{UserID: userID, ServerID: serverID}); err != nil {
			return fmt.Errorf("delete notifications: %w", err)
		}
		return m.revokeInvitesOf(ctx, q, actor, serverID, userID)
	})
}

// ServiceFlags returns the member's flags for every service of the server.
func (m *Members) ServiceFlags(ctx context.Context, actorID, serverID, userID uuid.UUID) ([]MemberServiceFlags, error) {
	if err := m.auth.Can(ctx, actorID, serverID, authz.MemberManage, nil); err != nil {
		return nil, err
	}
	t, err := loadTarget(ctx, m.store.Queries, serverID, userID)
	if err != nil {
		return nil, err
	}
	services, err := listServiceNames(ctx, m.store.Queries, serverID)
	if err != nil {
		return nil, err
	}
	return newServiceFlags(t.grants, services), nil
}

// SetServiceFlags replaces the service permissions of an operator with permissions for
// selected services, and keeps the others. A service missing from the list has none; one
// that is not on the server is apperr.ErrNotFound.
func (m *Members) SetServiceFlags(ctx context.Context, actor Actor, serverID, userID uuid.UUID, list map[uuid.UUID]ServiceFlags) ([]MemberServiceFlags, error) {
	var updated []MemberServiceFlags
	err := m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Manager) error {
		t, err := loadTarget(ctx, q, serverID, userID)
		if err != nil {
			return err
		}
		if t.role() != authz.RoleOperator {
			return apperr.New(apperr.CodeNotOperator)
		}
		if err := checkEditable(manager, t); err != nil {
			return err
		}
		services, err := listServiceNames(ctx, q, serverID)
		if err != nil {
			return err
		}
		known := 0
		selected := map[authz.Permission][]uuid.UUID{}
		for _, s := range services {
			f, listed := list[s.ID]
			if !listed {
				continue
			}
			known++
			for permission, on := range map[authz.Permission]bool{
				authz.ServiceStart: f.CanStart, authz.ServiceStop: f.CanStop,
				authz.ServiceRestart: f.CanRestart, authz.LogsRead: f.CanLogs,
			} {
				if on {
					selected[permission] = append(selected[permission], s.ID)
				}
			}
		}
		if known != len(list) {
			return apperr.ErrNotFound
		}
		grants := authz.Grants{}
		for permission, scope := range t.grants {
			if !permission.PerService() {
				grants[permission] = scope
			}
		}
		for permission, ids := range selected {
			grants[permission] = authz.SelectedServices(ids)
		}
		if t, err = m.apply(ctx, q, actor, manager, t, t.role(), grants, services); err != nil {
			return err
		}
		updated = newServiceFlags(t.grants, services)
		return nil
	})
	if err != nil {
		return nil, err
	}
	return updated, nil
}

func newServiceFlags(g authz.Grants, services []repository.ListServiceNamesRow) []MemberServiceFlags {
	out := make([]MemberServiceFlags, 0, len(services))
	for _, s := range services {
		out = append(out, MemberServiceFlags{ServiceID: s.ID, ServiceName: s.Name, Flags: flags(g, s.ID)})
	}
	return out
}

// viewer returns someone who may look at the members of the server.
func (m *Members) viewer(ctx context.Context, userID, serverID uuid.UUID) (authz.Manager, error) {
	if err := m.auth.Can(ctx, userID, serverID, authz.MemberManage, nil); err != nil {
		return authz.Manager{}, err
	}
	return m.auth.Manager(ctx, userID, serverID)
}

// manage runs fn under the lock on the server, for an actor who may manage its members.
// Every change to members, their permissions and invites takes this lock first.
func (m *Members) manage(ctx context.Context, actor Actor, serverID uuid.UUID, fn func(q *repository.Queries, manager authz.Manager) error) error {
	return changeServer(ctx, m.store, actor, serverID, authz.MemberManage, func(q *repository.Queries) error {
		manager, err := authz.New(q).Manager(ctx, actor.UserID, serverID)
		if err != nil {
			return err
		}
		return fn(q, manager)
	})
}

func (m *Members) recordMember(ctx context.Context, q *repository.Queries, actor Actor, serverID, userID uuid.UUID, action string, metadata map[string]any) error {
	return m.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &serverID, Action: action,
		TargetType: auditTargetMember, TargetID: &userID, Metadata: metadata,
	})
}

// getMember loads one member; a user who is not on the server is apperr.ErrNotFound.
func getMember(ctx context.Context, q *repository.Queries, serverID, userID uuid.UUID) (repository.ListServerMembersRow, error) {
	rows, err := q.ListServerMembers(ctx, repository.ListServerMembersParams{ServerID: serverID, UserID: &userID})
	if err != nil {
		return repository.ListServerMembersRow{}, fmt.Errorf("load member: %w", err)
	}
	if len(rows) == 0 {
		return repository.ListServerMembersRow{}, apperr.ErrNotFound
	}
	return rows[0], nil
}

// loadTargets loads the members of the server with what they hold, highest role first.
func loadTargets(ctx context.Context, q *repository.Queries, serverID uuid.UUID, userID *uuid.UUID) ([]target, error) {
	rows, err := q.ListServerMembers(ctx, repository.ListServerMembersParams{ServerID: serverID, UserID: userID})
	if err != nil {
		return nil, fmt.Errorf("load members: %w", err)
	}
	grants, err := authz.New(q).MemberGrants(ctx, serverID, userID)
	if err != nil {
		return nil, err
	}
	out := make([]target, 0, len(rows))
	for _, row := range rows {
		if g, ok := grants[row.UserID]; ok { // or they were removed in between
			out = append(out, target{ListServerMembersRow: row, grants: g})
		}
	}
	return out, nil
}

// loadTarget loads one member; a user who is not on the server is apperr.ErrNotFound.
func loadTarget(ctx context.Context, q *repository.Queries, serverID, userID uuid.UUID) (target, error) {
	found, err := loadTargets(ctx, q, serverID, &userID)
	if err != nil {
		return target{}, err
	}
	if len(found) == 0 {
		return target{}, apperr.ErrNotFound
	}
	return found[0], nil
}

func editableMember(ctx context.Context, q *repository.Queries, manager authz.Manager, userID uuid.UUID) (target, error) {
	t, err := loadTarget(ctx, q, manager.ServerID, userID)
	if err != nil {
		return target{}, err
	}
	return t, checkEditable(manager, t)
}

func checkEditable(manager authz.Manager, t target) error {
	switch {
	case t.role() == authz.RoleOwner:
		return apperr.New(apperr.CodeOwnerProtected)
	case !manager.MayEdit(t.role(), t.grants):
		return apperr.New(apperr.CodeRoleCeiling)
	default:
		return nil
	}
}

func listServiceNames(ctx context.Context, q *repository.Queries, serverID uuid.UUID) ([]repository.ListServiceNamesRow, error) {
	services, err := q.ListServiceNames(ctx, serverID)
	if err != nil {
		return nil, fmt.Errorf("load services: %w", err)
	}
	return services, nil
}
