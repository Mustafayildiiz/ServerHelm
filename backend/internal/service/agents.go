package service

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/longpoll"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

const (
	pairingCodeLength = 8
	pairingCodeTTL    = 10 * time.Minute
	// pairingCodeTries bounds the retries after drawing a code that is in use.
	pairingCodeTries = 3
	maxAgentText     = 200

	auditAgentPaired  = "agent.paired"
	auditAgentRevoked = "agent.revoked"
	auditTargetAgent  = "agent"
)

// PairingState is the progress of a pairing as its agent sees it.
type PairingState string

// Pairing states from docs/11-api-sozlesmesi.md.
const (
	PairingPending  PairingState = "pending"
	PairingApproved PairingState = "approved"
	PairingExpired  PairingState = "expired"
)

// AgentsConfig lists the dependencies of Agents.
type AgentsConfig struct {
	Store        *repository.Store
	Clock        clock.Clock
	Codes        *token.CodeHasher
	Polls        *longpoll.Hub
	OfflineAfter time.Duration
}

// Agents implements pairing, heartbeats and offline detection.
type Agents struct {
	store        *repository.Store
	clk          clock.Clock
	auth         *authz.Authorizer
	audit        *Audit
	codes        *token.CodeHasher
	polls        *longpoll.Hub
	offlineAfter time.Duration
}

// NewAgents validates cfg and returns an Agents service.
func NewAgents(cfg AgentsConfig) (*Agents, error) {
	if cfg.OfflineAfter <= 0 {
		return nil, errors.New("OFFLINE_AFTER must be positive")
	}
	return &Agents{
		store:        cfg.Store,
		clk:          cfg.Clock,
		auth:         authz.New(cfg.Store),
		audit:        NewAudit(cfg.Store, cfg.Clock),
		codes:        cfg.Codes,
		polls:        cfg.Polls,
		offlineAfter: cfg.OfflineAfter,
	}, nil
}

// Pairing is what a new agent needs to get itself paired.
type Pairing struct {
	Code      string // formatted for people
	Secret    string
	ExpiresAt time.Time
}

// StartPairing registers an agent that belongs to no server yet.
func (a *Agents) StartPairing(ctx context.Context, version string) (Pairing, error) {
	secret, err := token.NewRandom()
	if err != nil {
		return Pairing{}, err
	}
	for try := 1; ; try++ {
		code, err := token.NewCode(pairingCodeLength)
		if err != nil {
			return Pairing{}, err
		}
		now := a.clk.Now()
		expiresAt := now.Add(pairingCodeTTL)
		err = a.store.CreateAgent(ctx, repository.CreateAgentParams{
			PairingCodeHash: a.codes.Hash(code), PairingSecretHash: token.Hash(secret), PairingExpiresAt: expiresAt,
			Version: cleanText(version, maxAgentText), CreatedAt: now,
		})
		if isUniqueViolation(err) && try < pairingCodeTries {
			continue
		}
		if err != nil {
			return Pairing{}, fmt.Errorf("create agent: %w", err)
		}
		return Pairing{Code: token.FormatCode(code), Secret: secret, ExpiresAt: expiresAt}, nil
	}
}

// PairingStatus is the answer to an agent that waits for its approval.
type PairingStatus struct {
	State PairingState
	// Key and ServerName are set when the pairing was approved. Only this one
	// answer ever carries the key.
	Key        string
	ServerName string
}

// PairingStatus waits until the pairing is approved or expires, at most
// longpoll.MaxWait. An unknown secret, and one that has already been exchanged for
// a key, is apperr.ErrUnauthorized.
func (a *Agents) PairingStatus(ctx context.Context, secret string) (PairingStatus, error) {
	hash := token.Hash(secret)
	agent, err := a.agentByPairingSecret(ctx, hash)
	if err != nil {
		return PairingStatus{}, err
	}
	wait := min(longpoll.MaxWait, agent.PairingExpiresAt.Sub(a.clk.Now()))

	var status PairingStatus
	err = a.polls.Poll(ctx, agent.ID, wait, func(ctx context.Context) (bool, error) {
		var err error
		status, err = a.pairingStatus(ctx, hash)
		return status.State != PairingPending, err
	})
	if err != nil {
		return PairingStatus{}, err
	}
	return status, nil
}

func (a *Agents) pairingStatus(ctx context.Context, secretHash string) (PairingStatus, error) {
	agent, err := a.agentByPairingSecret(ctx, secretHash)
	switch {
	case err != nil:
		return PairingStatus{}, err
	case agent.TokenHash.Valid || agent.RevokedAt != nil:
		return PairingStatus{}, apperr.ErrUnauthorized
	case agent.ServerID != nil: // approved in time, even if the agent asks late
		return a.deliverKey(ctx, agent.ID)
	case !a.clk.Now().Before(agent.PairingExpiresAt):
		return PairingStatus{State: PairingExpired}, nil
	default:
		return PairingStatus{State: PairingPending}, nil
	}
}

func (a *Agents) agentByPairingSecret(ctx context.Context, secretHash string) (repository.Agent, error) {
	agent, err := a.store.GetAgentByPairingSecret(ctx, secretHash)
	if errors.Is(err, pgx.ErrNoRows) {
		return repository.Agent{}, apperr.ErrUnauthorized
	}
	if err != nil {
		return repository.Agent{}, fmt.Errorf("load pairing agent: %w", err)
	}
	return agent, nil
}

// deliverKey creates the agent's key. Of several concurrent requests one gets it.
func (a *Agents) deliverKey(ctx context.Context, agentID uuid.UUID) (PairingStatus, error) {
	key, err := token.NewAgentKey()
	if err != nil {
		return PairingStatus{}, err
	}
	serverName, err := a.store.DeliverAgentToken(ctx, repository.DeliverAgentTokenParams{ID: agentID, TokenHash: token.Hash(key)})
	if errors.Is(err, pgx.ErrNoRows) {
		return PairingStatus{}, apperr.ErrUnauthorized
	}
	if err != nil {
		return PairingStatus{}, fmt.Errorf("deliver agent key: %w", err)
	}
	return PairingStatus{State: PairingApproved, Key: key, ServerName: serverName}, nil
}

// Pair attaches the agent that shows code to the server. An unknown, expired or
// used code gives the same error, so that callers cannot tell them apart.
func (a *Agents) Pair(ctx context.Context, actor Actor, serverID uuid.UUID, code string) (ServerDetails, error) {
	if err := a.auth.Can(ctx, actor.UserID, serverID, authz.ServerManage, nil); err != nil {
		return ServerDetails{}, err
	}
	var agentID uuid.UUID
	var paired ServerDetails
	err := a.store.InTx(ctx, func(q *repository.Queries) error {
		server, err := lockServer(ctx, q, serverID)
		if err != nil {
			return err
		}
		now := a.clk.Now()
		// An agent that never got its key cannot be in use; the new one replaces it.
		if err := q.RevokeUndeliveredAgent(ctx, repository.RevokeUndeliveredAgentParams{ServerID: serverID, Now: now}); err != nil {
			return fmt.Errorf("revoke undelivered agent: %w", err)
		}
		active, err := q.HasActiveAgent(ctx, serverID)
		if err != nil {
			return fmt.Errorf("look for an active agent: %w", err)
		}
		if active {
			return apperr.New(apperr.CodeServerAlreadyPaired)
		}
		agentID, err = q.PairAgent(ctx, repository.PairAgentParams{
			ServerID: serverID, PairingCodeHash: a.codes.Hash(token.NormalizeCode(code)), Now: now,
		})
		if errors.Is(err, pgx.ErrNoRows) {
			return apperr.New(apperr.CodePairingCodeInvalid)
		}
		if err != nil {
			return fmt.Errorf("pair agent: %w", err)
		}
		if err := a.record(ctx, q, actor, server, agentID, auditAgentPaired); err != nil {
			return err
		}
		paired, err = serverDetails(ctx, q, actor.UserID, serverID)
		return err
	})
	if err != nil {
		return ServerDetails{}, err
	}
	a.polls.Wake(agentID)
	return paired, nil
}

// Revoke makes the server's agent key useless and the server ready for a new
// pairing. Services, members and permissions stay. Without an active agent it
// changes nothing and leaves no audit record.
func (a *Agents) Revoke(ctx context.Context, actor Actor, serverID uuid.UUID) (ServerDetails, error) {
	if err := a.auth.Can(ctx, actor.UserID, serverID, authz.ServerManage, nil); err != nil {
		return ServerDetails{}, err
	}
	var revoked ServerDetails
	err := a.store.InTx(ctx, func(q *repository.Queries) error {
		server, err := lockServer(ctx, q, serverID)
		if err != nil {
			return err
		}
		if err := a.revokeAgent(ctx, q, actor, server); err != nil {
			return err
		}
		revoked, err = serverDetails(ctx, q, actor.UserID, serverID)
		return err
	})
	if err != nil {
		return ServerDetails{}, err
	}
	a.polls.Wake(serverID) // the agent learns at once that its key is gone
	return revoked, nil
}

// revokeAgent needs the lock on server.
func (a *Agents) revokeAgent(ctx context.Context, q *repository.Queries, actor Actor, server repository.Server) error {
	now := a.clk.Now()
	agentID, err := q.RevokeActiveAgent(ctx, repository.RevokeActiveAgentParams{ServerID: server.ID, Now: now})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("revoke agent: %w", err)
	}
	if server.Status == serverStatusOnline && server.LastSeenAt != nil {
		if err := q.CreateServerStatusEvent(ctx, repository.CreateServerStatusEventParams{
			ServerID: server.ID, Status: serverStatusOffline, OccurredAt: *server.LastSeenAt,
		}); err != nil {
			return fmt.Errorf("record offline event: %w", err)
		}
	}
	if err := q.SetServerStatus(ctx, repository.SetServerStatusParams{ID: server.ID, Status: serverStatusPending}); err != nil {
		return fmt.Errorf("reset server status: %w", err)
	}
	if err := a.record(ctx, q, actor, server, agentID, auditAgentRevoked); err != nil {
		return err
	}

	// Nobody is left to report that a condition ended.
	if err := q.ClearAlerts(ctx, repository.ClearAlertsParams{ServerID: server.ID, Now: &now}); err != nil {
		return fmt.Errorf("resolve alerts: %w", err)
	}
	// Nor to run these or to report their result.
	return timeoutCommands(ctx, q, a.audit, repository.TimeoutCommandsParams{ServerID: server.ID, Now: now, AllUnfinished: true})
}

func (a *Agents) record(ctx context.Context, q *repository.Queries, actor Actor, server repository.Server, agentID uuid.UUID, action string) error {
	return a.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &server.ID, Action: action,
		TargetType: auditTargetAgent, TargetID: &agentID, Metadata: map[string]any{"name": server.Name},
	})
}

// AgentPrincipal is the authenticated agent behind a request.
type AgentPrincipal struct {
	ID       uuid.UUID
	ServerID uuid.UUID
}

// Authenticate resolves an agent key. A key that is unknown or revoked, or whose
// server was deleted, is agent_revoked, which tells the agent to wait for a new
// pairing. Any other kind of token is unauthorized.
func (a *Agents) Authenticate(ctx context.Context, key string) (AgentPrincipal, error) {
	if !token.IsAgentKey(key) {
		return AgentPrincipal{}, apperr.ErrUnauthorized
	}
	agent, err := a.store.GetAgentByToken(ctx, token.Hash(key))
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return AgentPrincipal{}, fmt.Errorf("load agent: %w", err)
	}
	if err != nil || agent.RevokedAt != nil || agent.ServerID == nil {
		return AgentPrincipal{}, apperr.New(apperr.CodeAgentRevoked)
	}
	return AgentPrincipal{ID: agent.ID, ServerID: *agent.ServerID}, nil
}

// lockAgentServer locks the server of an authenticated agent. The agent may have been
// revoked or its server deleted since then; it must not change anything any more.
func lockAgentServer(ctx context.Context, q *repository.Queries, agent AgentPrincipal) (repository.Server, error) {
	server, err := lockServer(ctx, q, agent.ServerID)
	if errors.Is(err, apperr.ErrNotFound) {
		return repository.Server{}, apperr.New(apperr.CodeAgentRevoked)
	}
	if err != nil {
		return repository.Server{}, err
	}
	active, err := q.IsAgentActive(ctx, agent.ID)
	if err != nil {
		return repository.Server{}, fmt.Errorf("check agent: %w", err)
	}
	if !active {
		return repository.Server{}, apperr.New(apperr.CodeAgentRevoked)
	}
	return server, nil
}

// Heartbeat is what an agent reports about itself and its machine.
type Heartbeat struct {
	Version  string
	OSInfo   string
	BootedAt *time.Time
	System   json.RawMessage // a HostSystem, not validated yet
}

// Heartbeat records a sign of life, brings the server online if it was not, and
// returns the server time.
func (a *Agents) Heartbeat(ctx context.Context, agent AgentPrincipal, hb Heartbeat) (time.Time, error) {
	system, err := encodeHostSystem(parseHostSystem(hb.System))
	if err != nil {
		return time.Time{}, err
	}
	var now time.Time
	err = a.store.InTx(ctx, func(q *repository.Queries) error {
		server, err := lockAgentServer(ctx, q, agent)
		if err != nil {
			return err
		}
		now = a.clk.Now() // under the lock, so that last_seen_at never goes back
		if err := q.SetAgentHeartbeat(ctx, repository.SetAgentHeartbeatParams{
			ID: agent.ID, Version: cleanText(hb.Version, maxAgentText), Now: now,
		}); err != nil {
			return fmt.Errorf("update agent: %w", err)
		}
		if err := q.SetServerHeartbeat(ctx, repository.SetServerHeartbeatParams{
			ID: server.ID, BootedAt: hb.BootedAt, OsInfo: cleanText(hb.OSInfo, maxAgentText), SystemInfo: system, Now: now,
		}); err != nil {
			return fmt.Errorf("update server: %w", err)
		}
		if server.Status == serverStatusOnline {
			return nil
		}
		if err := q.CreateServerStatusEvent(ctx, repository.CreateServerStatusEventParams{
			ServerID: server.ID, Status: serverStatusOnline, OccurredAt: now,
		}); err != nil {
			return fmt.Errorf("record online event: %w", err)
		}
		return nil
	})
	if err != nil {
		return time.Time{}, err
	}
	return now, nil
}

// MarkSilentOffline turns servers offline whose last heartbeat is too old. The
// status event carries the time of that heartbeat.
func (a *Agents) MarkSilentOffline(ctx context.Context) error {
	if _, err := a.store.MarkSilentServersOffline(ctx, a.clk.Now().Add(-a.offlineAfter)); err != nil {
		return fmt.Errorf("mark silent servers offline: %w", err)
	}
	return nil
}
