package service_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/testdb"
)

func TestAuditTransactions(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	store := repository.NewStore(pool)
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	audit := service.NewAudit(store, clk)
	ctx, disconnect := context.WithCancel(context.Background())
	target := uuid.New()

	// A record belongs to the transaction of its work and disappears with it.
	err := store.InTx(ctx, func(q *repository.Queries) error {
		if err := audit.Record(ctx, q, service.AuditSuccess, service.AuditEntry{Action: "command.created"}); err != nil {
			return err
		}
		return apperr.ErrForbidden
	})
	if !errors.Is(err, apperr.ErrForbidden) {
		t.Fatalf("err = %v", err)
	}

	// A denial stays, even when the caller has already hung up.
	disconnect()
	if err := audit.RecordDenied(ctx, service.AuditEntry{
		Action: "command.denied", TargetType: "service", TargetID: &target,
		Metadata: map[string]any{"service_name": "jellyfin", "action": "stop"},
	}); err != nil {
		t.Fatal(err)
	}

	var rows, matching int
	if err := pool.QueryRow(context.Background(), `
		SELECT count(*), count(*) FILTER (WHERE action = 'command.denied' AND result = 'denied' AND actor_user_id IS NULL
			AND server_id IS NULL AND ip IS NULL AND target_type = 'service' AND target_id = $1 AND created_at = $2
			AND metadata = '{"service_name": "jellyfin", "action": "stop"}')
		FROM audit_logs`, target, clk.Now()).Scan(&rows, &matching); err != nil {
		t.Fatal(err)
	}
	if rows != 1 || matching != 1 {
		t.Errorf("rows = %d, matching = %d, want only the denial", rows, matching)
	}
}
