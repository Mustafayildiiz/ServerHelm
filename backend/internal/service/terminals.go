package service

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/coder/websocket"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/longpoll"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/password"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

const (
	// terminalOfflineAfter is how long the program may be silent between two polls.
	terminalOfflineAfter = 90 * time.Second

	auditTerminalEnabled  = "terminal.enabled"
	auditTerminalDisabled = "terminal.disabled"
	auditTerminalOpened   = "terminal.opened"
	auditTerminalClosed   = "terminal.closed"
	auditTerminalDenied   = "terminal.denied"
)

// TerminalState says whether a terminal can be opened on a server.
type TerminalState string

// Terminal states from docs/11-api-sozlesmesi.md.
const (
	TerminalDisabled TerminalState = "disabled"
	TerminalOffline  TerminalState = "offline"
	TerminalReady    TerminalState = "ready"
)

func terminalState(enabled bool, lastSeen *time.Time, now time.Time) TerminalState {
	switch {
	case !enabled:
		return TerminalDisabled
	case lastSeen == nil || now.Sub(*lastSeen) >= terminalOfflineAfter:
		return TerminalOffline
	default:
		return TerminalReady
	}
}

// TerminalState returns the state of the terminal at now.
func (s ServerDetails) TerminalState(now time.Time) TerminalState {
	return terminalState(s.TerminalEnabled, s.TerminalLastSeenAt, now)
}

// Terminals opens terminals on servers, see docs/20-terminal.md.
type Terminals struct {
	store          *repository.Store
	clk            clock.Clock
	auth           *authz.Authorizer
	audit          *Audit
	polls          *longpoll.Hub
	logger         *slog.Logger
	hub            *terminal.Hub
	wrongPasswords *httpx.RateLimiter
	openings       *httpx.RateLimiter
}

// NewTerminals returns a Terminals service. Close it before the store.
func NewTerminals(store *repository.Store, clk clock.Clock, polls *longpoll.Hub, logger *slog.Logger) *Terminals {
	t := &Terminals{
		store: store, clk: clk, auth: authz.New(store), audit: NewAudit(store, clk), polls: polls, logger: logger,
		wrongPasswords: httpx.NewRateLimiter(clk, 5, 15*time.Minute),
		openings:       httpx.NewRateLimiter(clk, 20, time.Hour),
	}
	t.hub = terminal.NewHub(terminal.Config{Clock: clk, Allowed: t.allowed, Ended: t.ended})
	return t
}

// Close ends every open terminal.
func (t *Terminals) Close() {
	t.hub.Close()
}

// Enable gives the server's terminal program a new key. The old one stops working.
func (t *Terminals) Enable(ctx context.Context, agent AgentPrincipal) (string, error) {
	key, err := token.NewTerminalKey()
	if err != nil {
		return "", err
	}
	err = t.store.InTx(ctx, func(q *repository.Queries) error {
		server, err := lockAgentServer(ctx, q, agent)
		if err != nil {
			return err
		}
		if _, err := q.SetTerminalToken(ctx, repository.SetTerminalTokenParams{ID: agent.ID, TokenHash: token.Hash(key), Now: t.clk.Now()}); err != nil {
			return fmt.Errorf("store terminal key: %w", err)
		}
		return t.recordSwitch(ctx, q, agent, server, auditTerminalEnabled)
	})
	if err != nil {
		return "", err
	}
	t.dropHost(agent.ServerID)
	return key, nil
}

// Disable makes the terminal key useless. Without one it changes nothing.
func (t *Terminals) Disable(ctx context.Context, agent AgentPrincipal) error {
	err := t.store.InTx(ctx, func(q *repository.Queries) error {
		server, err := lockAgentServer(ctx, q, agent)
		if err != nil {
			return err
		}
		changed, err := q.ClearTerminalToken(ctx, agent.ID)
		if err != nil {
			return fmt.Errorf("clear terminal key: %w", err)
		}
		if changed == 0 {
			return nil
		}
		return t.recordSwitch(ctx, q, agent, server, auditTerminalDisabled)
	})
	if err != nil {
		return err
	}
	t.dropHost(agent.ServerID)
	return nil
}

func (t *Terminals) dropHost(serverID uuid.UUID) {
	t.hub.CloseServer(serverID, terminal.ServerOffline)
	t.polls.Wake(serverID)
}

func (t *Terminals) recordSwitch(ctx context.Context, q *repository.Queries, agent AgentPrincipal, server repository.Server, action string) error {
	return t.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		ServerID: &server.ID, Action: action, TargetType: auditTargetAgent, TargetID: &agent.ID, Metadata: map[string]any{"name": server.Name},
	})
}

// Authenticate resolves a terminal key. Every other kind of token is unauthorized.
func (t *Terminals) Authenticate(ctx context.Context, key string) (AgentPrincipal, error) {
	if !token.IsTerminalKey(key) {
		return AgentPrincipal{}, apperr.ErrUnauthorized
	}
	agent, err := t.store.GetTerminalAgent(ctx, token.Hash(key))
	if errors.Is(err, pgx.ErrNoRows) {
		return AgentPrincipal{}, apperr.ErrUnauthorized
	}
	if err != nil {
		return AgentPrincipal{}, fmt.Errorf("load terminal key: %w", err)
	}
	return AgentPrincipal{ID: agent.ID, ServerID: agent.ServerID}, nil
}

// Poll waits for sessions that the program has to join, at most longpoll.MaxWait. It
// fails as soon as the key is no longer valid.
func (t *Terminals) Poll(ctx context.Context, key string, agent AgentPrincipal) ([]uuid.UUID, error) {
	if err := t.store.SetTerminalSeen(ctx, repository.SetTerminalSeenParams{ID: agent.ID, Now: t.clk.Now()}); err != nil {
		return nil, fmt.Errorf("update terminal: %w", err)
	}
	waiting := []uuid.UUID{}
	err := t.polls.Poll(ctx, agent.ServerID, longpoll.MaxWait, func(ctx context.Context) (bool, error) {
		if _, err := t.Authenticate(ctx, key); err != nil {
			return false, err
		}
		waiting = t.hub.Waiting(agent.ServerID)
		return len(waiting) > 0, nil
	})
	if err != nil {
		return nil, err
	}
	return waiting, nil
}

// TerminalSession is a session that both sides have to join until ExpiresAt.
type TerminalSession struct {
	ID        uuid.UUID
	ExpiresAt time.Time
}

// Open starts a session for a user who gives their password again.
func (t *Terminals) Open(ctx context.Context, actor Actor, caller Principal, serverID uuid.UUID, plainPassword string) (TerminalSession, error) {
	none := TerminalSession{}
	denied := t.auth.Can(ctx, actor.UserID, serverID, authz.TerminalOpen, nil)
	if denied != nil && !errors.Is(denied, apperr.ErrForbidden) {
		return none, denied
	}
	server, err := t.store.GetTerminalServer(ctx, serverID)
	if errors.Is(err, pgx.ErrNoRows) {
		return none, apperr.ErrNotFound
	}
	if err != nil {
		return none, fmt.Errorf("load terminal of server: %w", err)
	}
	if denied != nil {
		return none, t.deny(ctx, actor, serverID, server.Name, "forbidden", denied)
	}

	// Reserve first and refund a right password, so that parallel guesses count.
	user := actor.UserID.String()
	if ok, retryAfter := t.wrongPasswords.Allow(user); !ok {
		return none, apperr.RateLimited(retryAfter)
	}
	ok, err := password.Verify(plainPassword, caller.User.PasswordHash)
	if err != nil {
		t.wrongPasswords.Refund(user)
		return none, fmt.Errorf("verify password: %w", err)
	}
	if !ok {
		return none, t.deny(ctx, actor, serverID, server.Name, "password", apperr.WithMessage(apperr.CodeInvalidCredentials, "Parola hatalı."))
	}
	t.wrongPasswords.Refund(user)

	now := t.clk.Now()
	switch terminalState(server.Enabled, server.TerminalLastSeenAt, now) {
	case TerminalDisabled:
		return none, apperr.New(apperr.CodeTerminalDisabled)
	case TerminalOffline:
		return none, apperr.New(apperr.CodeTerminalOffline)
	}
	if ok, retryAfter := t.openings.Allow(user); !ok {
		return none, apperr.RateLimited(retryAfter)
	}

	info := terminal.Info{
		ID: uuid.New(), ServerID: serverID, ServerName: server.Name, UserID: actor.UserID, FamilyID: caller.FamilyID, AgentID: *server.AgentID,
	}
	// First the record: a terminal that cannot be recorded is not opened.
	if err := t.record(ctx, AuditSuccess, actor, &serverID, serverID, auditTerminalOpened, map[string]any{
		"name": server.Name, "session_id": info.ID,
	}); err != nil {
		return none, err
	}
	if err := t.hub.Open(info); err != nil {
		// Close the pair of records.
		t.ended(ctx, info, terminal.NotConnected, 0)
		if errors.Is(err, terminal.ErrLimit) {
			return none, apperr.New(apperr.CodeTerminalLimit)
		}
		return none, apperr.New(apperr.CodeTerminalOffline) // the backend is shutting down
	}
	t.polls.Wake(serverID)
	return TerminalSession{ID: info.ID, ExpiresAt: now.Add(terminal.ConnectTimeout)}, nil
}

func (t *Terminals) deny(ctx context.Context, actor Actor, serverID uuid.UUID, name, reason string, denied error) error {
	if err := t.audit.RecordDenied(ctx, AuditEntry{
		Actor: &actor, ServerID: &serverID, Action: auditTerminalDenied,
		TargetType: auditTargetServer, TargetID: &serverID, Metadata: map[string]any{"name": name, "reason": reason},
	}); err != nil {
		return err
	}
	return denied
}

// JoinUser connects the phone that opened the session: another login of the same user has
// not given the password. It returns when the session is over.
func (t *Terminals) JoinUser(caller Principal, sessionID uuid.UUID, accept func() (*websocket.Conn, error)) error {
	return t.join(sessionID, terminal.User, func(s terminal.Info) bool { return s.UserID == caller.User.ID && s.FamilyID == caller.FamilyID }, accept)
}

// JoinHost connects the program of the server that the session is for.
func (t *Terminals) JoinHost(agent AgentPrincipal, sessionID uuid.UUID, accept func() (*websocket.Conn, error)) error {
	return t.join(sessionID, terminal.Host, func(s terminal.Info) bool { return s.AgentID == agent.ID }, accept)
}

func (t *Terminals) join(id uuid.UUID, side terminal.Side, mine func(terminal.Info) bool, accept func() (*websocket.Conn, error)) error {
	err := t.hub.Attach(id, side, mine, accept)
	if errors.Is(err, terminal.ErrNotFound) {
		return apperr.ErrNotFound
	}
	return err
}

func (t *Terminals) allowed(ctx context.Context, s terminal.Info) (bool, error) {
	err := t.auth.Can(ctx, s.UserID, s.ServerID, authz.TerminalOpen, nil)
	if errors.Is(err, apperr.ErrForbidden) || errors.Is(err, apperr.ErrNotFound) {
		return false, nil
	}
	if err != nil {
		t.logger.Error("terminal access check failed", "error", err)
		return false, err
	}
	return t.store.MayKeepTerminal(ctx, repository.MayKeepTerminalParams{
		UserID: s.UserID, FamilyID: s.FamilyID, AgentID: s.AgentID, Now: t.clk.Now(),
	})
}

func (t *Terminals) ended(ctx context.Context, s terminal.Info, reason terminal.Reason, duration time.Duration) {
	metadata := map[string]any{
		"name": s.ServerName, "session_id": s.ID, "reason": reason, "duration_s": int64(duration.Seconds()),
	}
	actor := Actor{UserID: s.UserID}
	err := t.record(ctx, AuditSuccess, actor, &s.ServerID, s.ServerID, auditTerminalClosed, metadata)
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23503" { // the server was deleted meanwhile
		err = t.record(ctx, AuditSuccess, actor, nil, s.ServerID, auditTerminalClosed, metadata)
	}
	if err != nil {
		t.logger.Error("end of terminal not recorded", "session_id", s.ID, "error", err)
	}
}

func (t *Terminals) record(ctx context.Context, result AuditResult, actor Actor, serverID *uuid.UUID, target uuid.UUID, action string, metadata map[string]any) error {
	return t.audit.Record(ctx, t.store.Queries, result, AuditEntry{
		Actor: &actor, ServerID: serverID, Action: action, TargetType: auditTargetServer, TargetID: &target, Metadata: metadata,
	})
}
