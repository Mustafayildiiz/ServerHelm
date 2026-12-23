package service

import (
	"context"
	"encoding/json"
	"fmt"
	"net/netip"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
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

// Audit writes audit records.
type Audit struct {
	store *repository.Store
	clk   clock.Clock
}

// NewAudit returns an audit writer.
func NewAudit(store *repository.Store, clk clock.Clock) *Audit {
	return &Audit{store: store, clk: clk}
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
