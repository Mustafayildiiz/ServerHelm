package service

import (
	"context"
	"errors"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/longpoll"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	serverStatusPending = "pending"
	serverStatusOnline  = "online"
	serverStatusOffline = "offline"

	auditServerCreated = "server.created"
	auditServerUpdated = "server.updated"
	auditServerDeleted = "server.deleted"
	auditTargetServer  = "server"
)

// defaultAlertRules are added to every new server, see
// docs/moduller/uyarilar-ve-bildirimler.md. A zero threshold means the kind has none.
var defaultAlertRules = []struct {
	kind      AlertKind
	threshold float32
	durationS int32
	severity  string
	enabled   bool
}{
	{AlertCPU, 90, 300, severityWarning, true},
	{AlertMem, 85, 300, severityWarning, true},
	{AlertDisk, 90, 300, severityCritical, true},
	{AlertTemp, 75, 300, severityWarning, false},
	{AlertAgentOffline, 0, 120, severityCritical, true},
	{AlertServiceDown, 0, 10, severityCritical, true},
}

// Health summarizes a server for lists and filters.
type Health string

// Health values from docs/11-api-sozlesmesi.md.
const (
	HealthPending Health = "pending"
	HealthOffline Health = "offline"
	HealthWarning Health = "warning"
	HealthOK      Health = "ok"
)

// Valid reports whether h is a known value.
func (h Health) Valid() bool {
	switch h {
	case HealthPending, HealthOffline, HealthWarning, HealthOK:
		return true
	default:
		return false
	}
}

func serverHealth(status string, openAlerts int64) Health {
	switch {
	case status == serverStatusPending:
		return HealthPending
	case status == serverStatusOffline:
		return HealthOffline
	case openAlerts > 0:
		return HealthWarning
	default:
		return HealthOK
	}
}

// ServerDetails is a server as one member sees it.
type ServerDetails struct {
	repository.ListServerDetailsRow
	Health     Health
	Membership authz.Membership
	System     *HostSystem // nil if the agent reported nothing
	// AssignableRoles are the presets that the user may give to others.
	AssignableRoles []authz.Role
}

// ServerFilter narrows a server list. Zero values do not filter.
type ServerFilter struct {
	Name   string // part of the name, case-insensitive
	Health Health
}

// ServerPatch holds the fields to change; nil leaves a field as it is.
type ServerPatch struct {
	Name        *string
	Description *string // empty clears it
}

// Servers implements server management.
type Servers struct {
	store *repository.Store
	clk   clock.Clock
	auth  *authz.Authorizer
	audit *Audit
	polls *longpoll.Hub
}

// NewServers returns a Servers service.
func NewServers(store *repository.Store, clk clock.Clock, polls *longpoll.Hub) *Servers {
	return &Servers{store: store, clk: clk, auth: authz.New(store), audit: NewAudit(store, clk), polls: polls}
}

// List returns the servers the user is a member of, newest first.
func (s *Servers) List(ctx context.Context, userID uuid.UUID, filter ServerFilter) ([]ServerDetails, error) {
	members, err := s.auth.Memberships(ctx, userID)
	if err != nil {
		return nil, err
	}
	servers, err := loadServerDetails(ctx, s.store.Queries, members, filter.Name)
	if err != nil {
		return nil, err
	}
	out := []ServerDetails{}
	for _, server := range servers {
		if filter.Health == "" || server.Health == filter.Health {
			out = append(out, server)
		}
	}
	return out, nil
}

// Get returns one server.
func (s *Servers) Get(ctx context.Context, userID, serverID uuid.UUID) (ServerDetails, error) {
	if err := s.auth.Can(ctx, userID, serverID, authz.ServerView, nil); err != nil {
		return ServerDetails{}, err
	}
	return serverDetails(ctx, s.store.Queries, userID, serverID)
}

// Create adds a server that waits for pairing, with the actor as its owner and the
// default alert rules.
func (s *Servers) Create(ctx context.Context, actor Actor, name, description string) (ServerDetails, error) {
	var created ServerDetails
	err := s.store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := lockActiveUser(ctx, q, actor.UserID); err != nil {
			return err
		}
		now := s.clk.Now()
		server, err := q.CreateServer(ctx, repository.CreateServerParams{
			Name: name, Description: optionalText(description), OwnerID: actor.UserID, CreatedAt: now,
		})
		if err != nil {
			return fmt.Errorf("create server: %w", err)
		}
		if _, err := q.CreateServerMember(ctx, repository.CreateServerMemberParams{
			ServerID: server.ID, UserID: actor.UserID, Role: string(authz.RoleOwner), CreatedAt: now,
		}); err != nil {
			return fmt.Errorf("create owner membership: %w", err)
		}
		for _, rule := range defaultAlertRules {
			params := repository.CreateAlertRuleParams{
				ServerID: server.ID, Metric: string(rule.kind), DurationS: rule.durationS,
				Severity: rule.severity, Enabled: rule.enabled, CreatedBy: &actor.UserID, CreatedAt: now,
			}
			if rule.threshold != 0 {
				params.Operator = pgtype.Text{String: operatorAbove, Valid: true}
				params.Threshold = pgtype.Float4{Float32: rule.threshold, Valid: true}
			}
			if _, err := q.CreateAlertRule(ctx, params); err != nil {
				return fmt.Errorf("create default %s rule: %w", rule.kind, err)
			}
		}
		if err := s.record(ctx, q, actor, server.ID, auditServerCreated, map[string]any{"name": name}); err != nil {
			return err
		}
		created, err = serverDetails(ctx, q, actor.UserID, server.ID)
		return err
	})
	if err != nil {
		return ServerDetails{}, err
	}
	return created, nil
}

// Update changes the name and description. A patch that changes nothing succeeds
// without an audit record.
func (s *Servers) Update(ctx context.Context, actor Actor, serverID uuid.UUID, patch ServerPatch) (ServerDetails, error) {
	if err := s.auth.Can(ctx, actor.UserID, serverID, authz.ServerManage, nil); err != nil {
		return ServerDetails{}, err
	}
	var updated ServerDetails
	err := s.store.InTx(ctx, func(q *repository.Queries) error {
		server, err := lockServer(ctx, q, serverID)
		if err != nil {
			return err
		}
		name, description := server.Name, server.Description
		if patch.Name != nil {
			name = *patch.Name
		}
		if patch.Description != nil {
			description = optionalText(*patch.Description)
		}
		changes := map[string]AuditChange{}
		if name != server.Name {
			changes["name"] = AuditChange{Old: server.Name, New: name}
		}
		if description != server.Description {
			changes["description"] = AuditChange{Old: server.Description, New: description}
		}
		if len(changes) > 0 {
			if err := q.SetServerInfo(ctx, repository.SetServerInfoParams{ID: serverID, Name: name, Description: description}); err != nil {
				return fmt.Errorf("update server: %w", err)
			}
			if err := s.record(ctx, q, actor, serverID, auditServerUpdated, map[string]any{"name": name, "changes": changes}); err != nil {
				return err
			}
		}
		updated, err = serverDetails(ctx, q, actor.UserID, serverID)
		return err
	})
	if err != nil {
		return ServerDetails{}, err
	}
	return updated, nil
}

// Delete removes the server and everything that belongs to it. Its audit records
// stay, without a server.
func (s *Servers) Delete(ctx context.Context, actor Actor, serverID uuid.UUID) error {
	if err := s.auth.Can(ctx, actor.UserID, serverID, authz.ServerManage, nil); err != nil {
		return err
	}
	err := s.store.InTx(ctx, func(q *repository.Queries) error {
		server, err := lockServer(ctx, q, serverID)
		if err != nil {
			return err
		}
		// Before the delete: server_id is a foreign key that the delete sets to NULL.
		if err := s.record(ctx, q, actor, serverID, auditServerDeleted, map[string]any{"name": server.Name}); err != nil {
			return err
		}
		if err := q.DeleteServer(ctx, serverID); err != nil {
			return fmt.Errorf("delete server: %w", err)
		}
		return nil
	})
	if err != nil {
		return err
	}
	s.polls.Wake(serverID) // the agent learns at once that its key is gone
	return nil
}

func (s *Servers) record(ctx context.Context, q *repository.Queries, actor Actor, serverID uuid.UUID, action string, metadata map[string]any) error {
	return s.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &serverID, Action: action,
		TargetType: auditTargetServer, TargetID: &serverID, Metadata: metadata,
	})
}

// changeServer runs fn in a transaction that holds the lock on the server, for an actor
// who has the permission on it. fn sees the result of every change before it.
func changeServer(ctx context.Context, store *repository.Store, actor Actor, serverID uuid.UUID, permission authz.Permission, fn func(q *repository.Queries) error) error {
	if err := authz.New(store).Can(ctx, actor.UserID, serverID, permission, nil); err != nil {
		return err
	}
	return store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := lockServer(ctx, q, serverID); err != nil {
			return err
		}
		// The actor may have been demoted or removed while waiting for the lock.
		if err := authz.New(q).Can(ctx, actor.UserID, serverID, permission, nil); err != nil {
			return err
		}
		return fn(q)
	})
}

// lockServer reads a server for update. It may have been deleted since the caller
// was authorized.
//
// To avoid deadlocks, a transaction locks rows in this order: server, user, agent, members
// and invites, services, commands, alert rules, alerts, notifications. Whoever changes
// something that belongs to a server locks the server first. Only the deletion of an
// account locks several servers, in the order of their IDs.
func lockServer(ctx context.Context, q *repository.Queries, serverID uuid.UUID) (repository.Server, error) {
	server, err := q.LockServer(ctx, serverID)
	if errors.Is(err, pgx.ErrNoRows) {
		return repository.Server{}, apperr.ErrNotFound
	}
	if err != nil {
		return repository.Server{}, fmt.Errorf("lock server: %w", err)
	}
	return server, nil
}

// serverDetails loads one server as userID sees it. It works inside a transaction
// and must follow a permission check.
func serverDetails(ctx context.Context, q *repository.Queries, userID, serverID uuid.UUID) (ServerDetails, error) {
	member, err := authz.New(q).Membership(ctx, userID, serverID)
	if err != nil {
		return ServerDetails{}, err
	}
	servers, err := loadServerDetails(ctx, q, []authz.Membership{member}, "")
	if err != nil {
		return ServerDetails{}, err
	}
	if len(servers) == 0 {
		return ServerDetails{}, apperr.ErrNotFound
	}
	return servers[0], nil
}

// loadServerDetails loads the servers of the given memberships, newest first.
func loadServerDetails(ctx context.Context, q *repository.Queries, members []authz.Membership, name string) ([]ServerDetails, error) {
	presets, err := authz.New(q).Presets(ctx)
	if err != nil {
		return nil, err
	}
	ids := make([]uuid.UUID, 0, len(members))
	byServer := make(map[uuid.UUID]authz.Membership, len(members))
	for _, m := range members {
		ids = append(ids, m.ServerID)
		byServer[m.ServerID] = m
	}
	rows, err := q.ListServerDetails(ctx, repository.ListServerDetailsParams{Ids: ids, NameQuery: name})
	if err != nil {
		return nil, fmt.Errorf("load servers: %w", err)
	}
	out := make([]ServerDetails, 0, len(rows))
	for _, row := range rows {
		system, err := decodeHostSystem(row.SystemInfo)
		if err != nil {
			return nil, err
		}
		out = append(out, ServerDetails{
			ListServerDetailsRow: row,
			System:               system,
			Health:               serverHealth(row.Status, row.OpenAlertCount),
			Membership:           byServer[row.ID],
			AssignableRoles:      presets.Assignable(byServer[row.ID]),
		})
	}
	return out, nil
}

// optionalText stores an empty string as NULL.
func optionalText(s string) pgtype.Text {
	return pgtype.Text{String: s, Valid: s != ""}
}
