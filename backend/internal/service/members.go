package service

import (
	"context"
	"errors"
	"fmt"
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
	auditServicePermissionUpdated = "service_permission.updated"
	auditTargetMember             = "member"
)

// MembersConfig lists the dependencies of Members.
type MembersConfig struct {
	Store         *repository.Store
	Clock         clock.Clock
	Codes         *token.CodeHasher
	PublicBaseURL string
}

// Members implements sharing a server: its members, the operators' service
// permissions and the invites.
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
	CanEdit bool
}

func newMember(row repository.ListServerMembersRow, viewer authz.Membership) Member {
	return Member{ListServerMembersRow: row, CanEdit: viewer.MayAssign(authz.Role(row.Role))}
}

// Grant is what a member may do with one service on top of their role. The
// same keys describe it in requests, responses and audit metadata.
type Grant struct {
	CanStart   bool `json:"can_start"`
	CanStop    bool `json:"can_stop"`
	CanRestart bool `json:"can_restart"`
	CanLogs    bool `json:"can_logs"`
}

// MemberGrant is a member's grant on a named service.
type MemberGrant struct {
	ServiceID   uuid.UUID
	ServiceName string
	Grant       Grant
}

// List returns the members of the server, highest role first.
func (m *Members) List(ctx context.Context, userID, serverID uuid.UUID) ([]Member, error) {
	if err := m.auth.Can(ctx, userID, serverID, authz.MemberManage, nil); err != nil {
		return nil, err
	}
	viewer, err := m.auth.Membership(ctx, userID, serverID)
	if err != nil {
		return nil, err
	}
	rows, err := m.store.ListServerMembers(ctx, repository.ListServerMembersParams{ServerID: serverID})
	if err != nil {
		return nil, fmt.Errorf("load members: %w", err)
	}
	out := make([]Member, 0, len(rows))
	for _, row := range rows {
		out = append(out, newMember(row, viewer))
	}
	return out, nil
}

// ChangeRole gives a member another role. Their service permissions and usable
// invites belonged to the old role and end with it. Setting the role a member
// already has changes nothing and leaves no audit record.
func (m *Members) ChangeRole(ctx context.Context, actor Actor, serverID, userID uuid.UUID, role authz.Role) (Member, error) {
	var changed Member
	err := m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Membership) error {
		target, err := editableMember(ctx, q, manager, userID)
		if err != nil {
			return err
		}
		if !manager.MayAssign(role) {
			return apperr.New(apperr.CodeRoleCeiling)
		}
		if target.Role != string(role) {
			if err := q.SetServerMemberRole(ctx, repository.SetServerMemberRoleParams{ID: target.ID, Role: string(role)}); err != nil {
				return fmt.Errorf("change role: %w", err)
			}
			if err := q.DeleteServicePermissions(ctx, target.ID); err != nil {
				return fmt.Errorf("delete service permissions: %w", err)
			}
			if err := m.recordMember(ctx, q, actor, serverID, userID, auditMemberRoleChanged, map[string]any{
				"member_name": target.DisplayName, "old_role": target.Role, "new_role": role,
			}); err != nil {
				return err
			}
			if err := m.revokeInvitesOf(ctx, q, actor, serverID, userID); err != nil {
				return err
			}
			if target, err = getMember(ctx, q, serverID, userID); err != nil {
				return err
			}
		}
		changed = newMember(target, manager)
		return nil
	})
	if err != nil {
		return Member{}, err
	}
	return changed, nil
}

// Remove ends a membership together with the member's service permissions, usable
// invites and notification preference for the server. Commands they already gave
// still run.
func (m *Members) Remove(ctx context.Context, actor Actor, serverID, userID uuid.UUID) error {
	return m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Membership) error {
		target, err := editableMember(ctx, q, manager, userID)
		if err != nil {
			return err
		}
		if err := m.recordMember(ctx, q, actor, serverID, userID, auditMemberRemoved, map[string]any{
			"member_name": target.DisplayName, "role": target.Role,
		}); err != nil {
			return err
		}
		if err := q.DeleteServerMember(ctx, target.ID); err != nil {
			return fmt.Errorf("delete member: %w", err)
		}
		if err := q.DeleteServerNotificationPreference(ctx, repository.DeleteServerNotificationPreferenceParams{
			UserID: userID, ServerID: serverID,
		}); err != nil {
			return fmt.Errorf("delete notification preference: %w", err)
		}
		return m.revokeInvitesOf(ctx, q, actor, serverID, userID)
	})
}

// ServicePermissions returns the member's grants on every service of the server.
func (m *Members) ServicePermissions(ctx context.Context, actorID, serverID, userID uuid.UUID) ([]MemberGrant, error) {
	if err := m.auth.Can(ctx, actorID, serverID, authz.MemberManage, nil); err != nil {
		return nil, err
	}
	target, err := getMember(ctx, m.store.Queries, serverID, userID)
	if err != nil {
		return nil, err
	}
	return listServicePermissions(ctx, m.store.Queries, serverID, target.ID)
}

// SetServicePermissions replaces all grants of an operator. A service missing from
// grants loses its grant; one that is not on the server is apperr.ErrNotFound. Only
// services whose grant changed are recorded.
func (m *Members) SetServicePermissions(ctx context.Context, actor Actor, serverID, userID uuid.UUID, grants map[uuid.UUID]Grant) ([]MemberGrant, error) {
	var updated []MemberGrant
	err := m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Membership) error {
		target, err := getMember(ctx, q, serverID, userID)
		if err != nil {
			return err
		}
		if authz.Role(target.Role) != authz.RoleOperator {
			return apperr.New(apperr.CodeNotOperator)
		}
		if err := checkEditable(manager, target); err != nil {
			return err
		}
		updated, err = listServicePermissions(ctx, q, serverID, target.ID)
		if err != nil {
			return err
		}
		known := 0
		for i := range updated {
			service := &updated[i]
			grant, listed := grants[service.ServiceID]
			if listed {
				known++
			}
			if grant == service.Grant {
				continue
			}
			if err := m.setServiceGrant(ctx, q, actor, serverID, target, *service, grant); err != nil {
				return err
			}
			service.Grant = grant
		}
		if known != len(grants) {
			return apperr.ErrNotFound
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	return updated, nil
}

func (m *Members) setServiceGrant(ctx context.Context, q *repository.Queries, actor Actor, serverID uuid.UUID, target repository.ListServerMembersRow, old MemberGrant, grant Grant) error {
	if err := q.SetServicePermission(ctx, repository.SetServicePermissionParams{
		ServerMemberID: target.ID, ServiceID: old.ServiceID,
		CanStart: grant.CanStart, CanStop: grant.CanStop, CanRestart: grant.CanRestart, CanLogs: grant.CanLogs,
	}); err != nil {
		return fmt.Errorf("set service permission: %w", err)
	}
	return m.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &serverID, Action: auditServicePermissionUpdated,
		TargetType: auditTargetService, TargetID: &old.ServiceID,
		Metadata: map[string]any{"member_name": target.DisplayName, "service_name": old.ServiceName, "old": old.Grant, "new": grant},
	})
}

// manage runs fn in a transaction that holds the lock on the server, for an actor
// who may manage its members. Every change to members, their permissions and
// invites takes this lock first, so fn sees the result of the change before it.
func (m *Members) manage(ctx context.Context, actor Actor, serverID uuid.UUID, fn func(q *repository.Queries, manager authz.Membership) error) error {
	if err := m.auth.Can(ctx, actor.UserID, serverID, authz.MemberManage, nil); err != nil {
		return err
	}
	return m.store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := lockServer(ctx, q, serverID); err != nil {
			return err
		}
		// The actor may have been demoted or removed while waiting for the lock.
		auth := authz.New(q)
		if err := auth.Can(ctx, actor.UserID, serverID, authz.MemberManage, nil); err != nil {
			return err
		}
		manager, err := auth.Membership(ctx, actor.UserID, serverID)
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

func editableMember(ctx context.Context, q *repository.Queries, manager authz.Membership, userID uuid.UUID) (repository.ListServerMembersRow, error) {
	target, err := getMember(ctx, q, manager.ServerID, userID)
	if err != nil {
		return repository.ListServerMembersRow{}, err
	}
	return target, checkEditable(manager, target)
}

// checkEditable applies the owner protection and the role ceiling. The ceiling also
// keeps members from editing themselves, because nobody may give their own role.
func checkEditable(manager authz.Membership, target repository.ListServerMembersRow) error {
	switch role := authz.Role(target.Role); {
	case role == authz.RoleOwner:
		return apperr.New(apperr.CodeOwnerProtected)
	case !manager.MayAssign(role):
		return apperr.New(apperr.CodeRoleCeiling)
	default:
		return nil
	}
}

func listServicePermissions(ctx context.Context, q *repository.Queries, serverID, memberID uuid.UUID) ([]MemberGrant, error) {
	rows, err := q.ListServicePermissions(ctx, repository.ListServicePermissionsParams{ServerID: serverID, ServerMemberID: memberID})
	if err != nil {
		return nil, fmt.Errorf("load service permissions: %w", err)
	}
	out := make([]MemberGrant, 0, len(rows))
	for _, row := range rows {
		out = append(out, MemberGrant{
			ServiceID: row.ServiceID, ServiceName: row.ServiceName,
			Grant: Grant{CanStart: row.CanStart, CanStop: row.CanStop, CanRestart: row.CanRestart, CanLogs: row.CanLogs},
		})
	}
	return out, nil
}
