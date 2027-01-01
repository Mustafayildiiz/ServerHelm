// Package authz holds the single authorization decision point of the backend.
// Its rules are defined in docs/06-kimlik-ve-yetki.md.
package authz

import (
	"context"
	"fmt"
	"slices"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

// Role is a member's role on one server. Except for the owner it is only the preset
// that the member's permissions started from, and decides nothing.
type Role string

// Roles seeded by the migrations.
const (
	RoleOwner    Role = "owner"
	RoleAdmin    Role = "admin"
	RoleOperator Role = "operator"
	RoleViewer   Role = "viewer"
)

// Valid reports whether r is a known role.
func (r Role) Valid() bool {
	switch r {
	case RoleOwner, RoleAdmin, RoleOperator, RoleViewer:
		return true
	default:
		return false
	}
}

// Permission is a permission code from the documented table.
type Permission string

// Permission codes.
const (
	ServerView     Permission = "server.view"
	ServerManage   Permission = "server.manage"
	ServiceView    Permission = "service.view"
	ServiceStart   Permission = "service.start"
	ServiceStop    Permission = "service.stop"
	ServiceRestart Permission = "service.restart"
	LogsRead       Permission = "logs.read"
	CommandHistory Permission = "command.history"
	MemberManage   Permission = "member.manage"
	TerminalOpen   Permission = "terminal.open"
	AlertManage    Permission = "alert.manage"
	AlertAck       Permission = "alert.ack"
	ReportView     Permission = "report.view"
	AuditRead      Permission = "audit.read"
	BackupRun      Permission = "backup.run"
	AISummary      Permission = "ai.summary"
)

// Capabilities are reported in the order of the matrix.
var (
	allPermissions = []Permission{
		ServerView, ServerManage, ServiceView, ServiceStart, ServiceStop, ServiceRestart, LogsRead,
		CommandHistory, MemberManage, TerminalOpen, AlertManage, AlertAck, ReportView, AuditRead, BackupRun, AISummary,
	}
	servicePermissions = []Permission{ServiceStart, ServiceStop, ServiceRestart, LogsRead}
)

// Querier reads the rows a decision is based on. *repository.Queries implements
// it, so an Authorizer can also run inside a transaction.
type Querier interface {
	ListMemberships(ctx context.Context, arg repository.ListMembershipsParams) ([]repository.ListMembershipsRow, error)
	ListServiceGrants(ctx context.Context, arg repository.ListServiceGrantsParams) ([]repository.ListServiceGrantsRow, error)
	ListMemberGrants(ctx context.Context, arg repository.ListMemberGrantsParams) ([]repository.ListMemberGrantsRow, error)
	ListRolePermissionMatrix(ctx context.Context) ([]repository.ListRolePermissionMatrixRow, error)
}

// Authorizer decides what a user may do. Nothing is cached: a changed permission
// applies to the next request.
type Authorizer struct {
	q Querier
}

// New returns an Authorizer that reads through q.
func New(q Querier) *Authorizer {
	return &Authorizer{q: q}
}

// Can returns nil when the user may use permission on the server.
// It returns apperr.ErrNotFound when the server does not exist or the user is not
// a member, so existence never leaks, and apperr.ErrForbidden when a member lacks
// the permission. Actions on one service must pass serviceID; a service that is
// not on this server is also ErrNotFound.
func (a *Authorizer) Can(ctx context.Context, userID, serverID uuid.UUID, permission Permission, serviceID *uuid.UUID) error {
	m, err := a.Membership(ctx, userID, serverID)
	if err != nil {
		return err
	}
	var grant *repository.ListServiceGrantsRow
	if serviceID != nil {
		grants, err := a.serviceGrants(ctx, m, []uuid.UUID{*serviceID})
		if err != nil {
			return err
		}
		if len(grants) == 0 {
			return apperr.ErrNotFound
		}
		grant = &grants[0]
	}
	if !m.allowed(permission, grant) {
		return apperr.ErrForbidden
	}
	return nil
}

// Membership is a user's standing on one server.
type Membership struct {
	ServerID uuid.UUID
	Role     Role

	id          uuid.UUID
	permissions []string
}

// allowed is the only authorization rule. Can and every capabilities list go
// through it. grant is nil when the question is not about one service.
func (m Membership) allowed(permission Permission, grant *repository.ListServiceGrantsRow) bool {
	switch {
	case m.Role == RoleOwner:
		return slices.Contains(allPermissions, permission)
	case permission == ServerView, permission == ServiceView: // every member may look
		return true
	case permission == TerminalOpen: // only together with MemberManage, see serverWide
		return serverWide(m.permissions)[TerminalOpen].All
	case slices.Contains(configurable, permission) && slices.Contains(m.permissions, string(permission)):
		return true
	case grant == nil:
		return false
	}
	switch permission {
	case ServiceStart:
		return grant.CanStart
	case ServiceStop:
		return grant.CanStop
	case ServiceRestart:
		return grant.CanRestart
	case LogsRead:
		return grant.CanLogs
	default:
		return false
	}
}

func (m Membership) capabilities(candidates []Permission, grant *repository.ListServiceGrantsRow) []Permission {
	out := []Permission{}
	for _, p := range candidates {
		if m.allowed(p, grant) {
			out = append(out, p)
		}
	}
	return out
}

// Capabilities lists the permissions the member holds on the whole server.
// Per-service grants are not included; see ServiceCapabilities.
func (m Membership) Capabilities() []Permission {
	return m.capabilities(allPermissions, nil)
}

// Membership returns the user's membership of the server, or apperr.ErrNotFound.
func (a *Authorizer) Membership(ctx context.Context, userID, serverID uuid.UUID) (Membership, error) {
	found, err := a.memberships(ctx, repository.ListMembershipsParams{UserID: userID, ServerID: &serverID})
	if err != nil {
		return Membership{}, err
	}
	if len(found) == 0 {
		return Membership{}, apperr.ErrNotFound
	}
	return found[0], nil
}

// Memberships returns every server the user is a member of, in no particular order.
func (a *Authorizer) Memberships(ctx context.Context, userID uuid.UUID) ([]Membership, error) {
	return a.memberships(ctx, repository.ListMembershipsParams{UserID: userID})
}

func (a *Authorizer) memberships(ctx context.Context, arg repository.ListMembershipsParams) ([]Membership, error) {
	rows, err := a.q.ListMemberships(ctx, arg)
	if err != nil {
		return nil, fmt.Errorf("load memberships: %w", err)
	}
	out := make([]Membership, 0, len(rows))
	for _, row := range rows {
		out = append(out, Membership{ServerID: row.ServerID, Role: Role(row.Role), id: row.ID, permissions: row.Permissions})
	}
	return out, nil
}

// ServiceCapabilities lists what the user may do with each given service. Services
// that are not on the server are missing from the result; a non-member gets
// apperr.ErrNotFound.
func (a *Authorizer) ServiceCapabilities(ctx context.Context, userID, serverID uuid.UUID, serviceIDs []uuid.UUID) (map[uuid.UUID][]Permission, error) {
	m, err := a.Membership(ctx, userID, serverID)
	if err != nil {
		return nil, err
	}
	grants, err := a.serviceGrants(ctx, m, serviceIDs)
	if err != nil {
		return nil, err
	}
	out := make(map[uuid.UUID][]Permission, len(grants))
	for i := range grants {
		out[grants[i].ServiceID] = m.capabilities(servicePermissions, &grants[i])
	}
	return out, nil
}

func (a *Authorizer) serviceGrants(ctx context.Context, m Membership, serviceIDs []uuid.UUID) ([]repository.ListServiceGrantsRow, error) {
	grants, err := a.q.ListServiceGrants(ctx, repository.ListServiceGrantsParams{
		ServerMemberID: m.id, ServerID: m.ServerID, ServiceIds: serviceIDs,
	})
	if err != nil {
		return nil, fmt.Errorf("load service grants: %w", err)
	}
	return grants, nil
}
