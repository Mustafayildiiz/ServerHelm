package service

import (
	"context"
	"encoding/json"
	"fmt"
	"net/netip"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

// AuditResult is the outcome stored with an audit record.
type AuditResult string

// Audit results.
const (
	AuditSuccess AuditResult = "success"
	AuditDenied  AuditResult = "denied"
	AuditFailed  AuditResult = "failed"
)

// Valid reports whether r is a known value.
func (r AuditResult) Valid() bool {
	return r == AuditSuccess || r == AuditDenied || r == AuditFailed
}

// deniedAuditTimeout bounds the write of a denial, which outlives its request.
const deniedAuditTimeout = 5 * time.Second

// Actor is the user behind a request, as recorded in the audit log.
type Actor struct {
	UserID uuid.UUID
	IP     *netip.Addr
}

// AuditEntry is one audit record. Action codes, target types and metadata keys are
// listed in docs/moduller/denetim-kaydi.md. Metadata must never hold a password,
// token, code or log output.
type AuditEntry struct {
	Actor      *Actor     // nil when the system or an agent acted
	ServerID   *uuid.UUID // nil for account events
	Action     string
	TargetType string
	TargetID   *uuid.UUID
	Metadata   map[string]any
}

// Audit writes and lists audit records.
type Audit struct {
	store *repository.Store
	clk   clock.Clock
	auth  *authz.Authorizer
}

// NewAudit returns an Audit service.
func NewAudit(store *repository.Store, clk clock.Clock) *Audit {
	return &Audit{store: store, clk: clk, auth: authz.New(store)}
}

// Record writes e through q, the transaction of the work it describes. The caller
// must return the error, so that work which cannot be recorded is rolled back.
func (a *Audit) Record(ctx context.Context, q *repository.Queries, result AuditResult, e AuditEntry) error {
	metadata := []byte("{}")
	if len(e.Metadata) > 0 {
		var err error
		if metadata, err = json.Marshal(e.Metadata); err != nil {
			return fmt.Errorf("encode audit metadata: %w", err)
		}
	}
	params := repository.CreateAuditLogParams{
		ServerID:   e.ServerID,
		Action:     e.Action,
		Result:     string(result),
		TargetType: pgtype.Text{String: e.TargetType, Valid: e.TargetType != ""},
		TargetID:   e.TargetID,
		Metadata:   metadata,
		CreatedAt:  a.clk.Now(),
	}
	if e.Actor != nil {
		params.ActorUserID, params.Ip = &e.Actor.UserID, e.Actor.IP
	}
	if err := q.CreateAuditLog(ctx, params); err != nil {
		return fmt.Errorf("write audit log: %w", err)
	}
	return nil
}

// RecordDenied writes a rejected attempt in its own transaction, so the record
// stays although the work is not done. It must not be called inside InTx. A caller
// who disconnects cannot prevent it.
func (a *Audit) RecordDenied(ctx context.Context, e AuditEntry) error {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), deniedAuditTimeout)
	defer cancel()
	return a.Record(ctx, a.store.Queries, AuditDenied, e)
}

// AuditChange is one entry of the "changes" metadata key.
type AuditChange struct {
	Old any `json:"old"`
	New any `json:"new"`
}

// AuditFilter narrows a list of audit records. Zero values do not filter.
type AuditFilter struct {
	Name    string // part of the name of the actor or the target, case-insensitive
	Result  AuditResult
	Action  string
	ActorID *uuid.UUID
	From    *time.Time // inclusive
	To      *time.Time // exclusive
}

// List returns the audit records of the server, newest first.
func (a *Audit) List(ctx context.Context, userID, serverID uuid.UUID, filter AuditFilter, page httpx.PageParams) (httpx.Page[repository.ListAuditLogsRow], error) {
	none := httpx.Page[repository.ListAuditLogsRow]{}
	if err := a.auth.Can(ctx, userID, serverID, authz.AuditRead, nil); err != nil {
		return none, err
	}
	params := repository.ListAuditLogsParams{
		ServerID: serverID, NameQuery: filter.Name, Result: string(filter.Result), Action: filter.Action,
		ActorUserID: filter.ActorID, CreatedFrom: filter.From, CreatedBefore: filter.To, MaxRows: int32(page.Limit) + 1,
	}
	if page.Cursor != nil {
		params.CursorTime, params.CursorID = &page.Cursor.Time, &page.Cursor.ID
	}
	logs, err := a.store.ListAuditLogs(ctx, params)
	if err != nil {
		return none, fmt.Errorf("load audit logs: %w", err)
	}
	return firstPage(logs, page.Limit, func(l repository.ListAuditLogsRow) (time.Time, uuid.UUID) { return l.CreatedAt, l.ID }), nil
}
