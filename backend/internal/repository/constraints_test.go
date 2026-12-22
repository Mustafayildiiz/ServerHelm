package repository_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/testdb"
)

const (
	ownerRoleID  = "00000000-0000-0000-0000-000000000001"
	adminRoleID  = "00000000-0000-0000-0000-000000000002"
	viewerRoleID = "00000000-0000-0000-0000-000000000004"

	pgUniqueViolation = "23505"
	pgCheckViolation  = "23514"
)

type fixture struct {
	user1ID   uuid.UUID
	user2ID   uuid.UUID
	serverID  uuid.UUID
	serviceID uuid.UUID
}

func setupFixture(t *testing.T, pool *pgxpool.Pool) fixture {
	t.Helper()
	f := fixture{
		user1ID:   uuid.New(),
		user2ID:   uuid.New(),
		serverID:  uuid.New(),
		serviceID: uuid.New(),
	}
	mustExec(t, pool, `INSERT INTO users (id, email, password_hash, display_name) VALUES ($1, $2, 'h', 'User One')`,
		f.user1ID, f.user1ID.String()+"@serverhelm.test")
	mustExec(t, pool, `INSERT INTO users (id, email, password_hash, display_name) VALUES ($1, $2, 'h', 'User Two')`,
		f.user2ID, f.user2ID.String()+"@serverhelm.test")
	mustExec(t, pool, `INSERT INTO servers (id, name, owner_id) VALUES ($1, 'Home', $2)`, f.serverID, f.user1ID)
	mustExec(t, pool, `INSERT INTO server_members (server_id, user_id, role_id) VALUES ($1, $2, $3)`, f.serverID, f.user1ID, ownerRoleID)
	mustExec(t, pool, `INSERT INTO services (id, server_id, external_ref, name, kind, image, status) VALUES ($1, $2, 'minecraft', 'minecraft', 'game_server', 'itzg/minecraft-server', 'stopped')`,
		f.serviceID, f.serverID)
	return f
}

func mustExec(t *testing.T, pool *pgxpool.Pool, sql string, args ...any) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), sql, args...); err != nil {
		t.Fatalf("exec failed: %v\nsql: %s", err, sql)
	}
}

func assertSQLState(t *testing.T, err error, wantCode string) {
	t.Helper()
	if err == nil {
		t.Fatalf("expected SQLSTATE %s, got nil", wantCode)
	}
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) {
		t.Fatalf("expected *pgconn.PgError (%s), got %T: %v", wantCode, err, err)
	}
	if pgErr.Code != wantCode {
		t.Fatalf("SQLSTATE = %s (%s), want %s", pgErr.Code, pgErr.ConstraintName, wantCode)
	}
}

func TestSingleOwnerConstraint(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	f := setupFixture(t, pool)

	_, err := pool.Exec(context.Background(),
		`INSERT INTO server_members (server_id, user_id, role_id) VALUES ($1, $2, $3)`,
		f.serverID, f.user2ID, ownerRoleID)
	assertSQLState(t, err, pgUniqueViolation)

	// Non-owner role on the same server succeeds.
	mustExec(t, pool,
		`INSERT INTO server_members (server_id, user_id, role_id) VALUES ($1, $2, $3)`,
		f.serverID, f.user2ID, adminRoleID)
}

func TestSingleActiveLifecycleCommandConstraint(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	f := setupFixture(t, pool)
	expires := time.Now().UTC().Add(5 * time.Minute)

	cmd1 := uuid.New()
	mustExec(t, pool, `
		INSERT INTO commands (id, server_id, service_id, requested_by, action, status, idempotency_key, expires_at)
		VALUES ($1, $2, $3, $4, 'start', 'queued', $5, $6)
	`, cmd1, f.serverID, f.serviceID, f.user1ID, uuid.New(), expires)

	// Second active lifecycle command must fail.
	_, err := pool.Exec(context.Background(), `
		INSERT INTO commands (server_id, service_id, requested_by, action, status, idempotency_key, expires_at)
		VALUES ($1, $2, $3, 'stop', 'queued', $4, $5)
	`, f.serverID, f.serviceID, f.user1ID, uuid.New(), expires)
	assertSQLState(t, err, pgUniqueViolation)

	// Concurrent logs_tail command must succeed.
	mustExec(t, pool, `
		INSERT INTO commands (server_id, service_id, requested_by, action, status, idempotency_key, expires_at)
		VALUES ($1, $2, $3, 'logs_tail', 'queued', $4, $5)
	`, f.serverID, f.serviceID, f.user1ID, uuid.New(), expires)

	// Once finished, another lifecycle command succeeds.
	mustExec(t, pool, `UPDATE commands SET status = 'succeeded', finished_at = now() WHERE id = $1`, cmd1)
	mustExec(t, pool, `
		INSERT INTO commands (server_id, service_id, requested_by, action, status, idempotency_key, expires_at)
		VALUES ($1, $2, $3, 'restart', 'sent', $4, $5)
	`, f.serverID, f.serviceID, f.user1ID, uuid.New(), expires)
}

func TestAlertDeduplicationConstraint(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	f := setupFixture(t, pool)

	cpuRuleID := uuid.New()
	mustExec(t, pool, `
		INSERT INTO alert_rules (id, server_id, metric, operator, threshold, duration_s, severity, enabled)
		VALUES ($1, $2, 'cpu', 'gt', 90, 300, 'warning', true)
	`, cpuRuleID, f.serverID)

	// First server-level alert (service_id NULL).
	alert1 := uuid.New()
	mustExec(t, pool, `
		INSERT INTO alerts (id, rule_id, server_id, service_id, metric, severity, threshold, value, title, status)
		VALUES ($1, $2, $3, NULL, 'cpu', 'warning', 90, 95, 'CPU %95', 'open')
	`, alert1, cpuRuleID, f.serverID)

	// Second active alert for (cpuRuleID, NULL) must fail because of NULLS NOT DISTINCT.
	_, err := pool.Exec(context.Background(), `
		INSERT INTO alerts (rule_id, server_id, service_id, metric, severity, threshold, value, title, status)
		VALUES ($1, $2, NULL, 'cpu', 'warning', 90, 96, 'CPU %96', 'open')
	`, cpuRuleID, f.serverID)
	assertSQLState(t, err, pgUniqueViolation)

	// Resolving manually without condition_cleared_at still prevents reopening.
	mustExec(t, pool, `UPDATE alerts SET status = 'resolved', resolved_at = now() WHERE id = $1`, alert1)
	_, err = pool.Exec(context.Background(), `
		INSERT INTO alerts (rule_id, server_id, service_id, metric, severity, threshold, value, title, status)
		VALUES ($1, $2, NULL, 'cpu', 'warning', 90, 97, 'CPU %97', 'open')
	`, cpuRuleID, f.serverID)
	assertSQLState(t, err, pgUniqueViolation)

	// After condition_cleared_at is set, a new alert can open.
	mustExec(t, pool, `UPDATE alerts SET condition_cleared_at = now() WHERE id = $1`, alert1)
	mustExec(t, pool, `
		INSERT INTO alerts (rule_id, server_id, service_id, metric, severity, threshold, value, title, status)
		VALUES ($1, $2, NULL, 'cpu', 'warning', 90, 94, 'CPU %94', 'open')
	`, cpuRuleID, f.serverID)

	// Service-level dedup.
	svcRuleID := uuid.New()
	mustExec(t, pool, `
		INSERT INTO alert_rules (id, server_id, metric, duration_s, severity, enabled)
		VALUES ($1, $2, 'service_down', 10, 'critical', true)
	`, svcRuleID, f.serverID)
	mustExec(t, pool, `
		INSERT INTO alerts (rule_id, server_id, service_id, metric, severity, title, status)
		VALUES ($1, $2, $3, 'service_down', 'critical', 'minecraft durdu', 'open')
	`, svcRuleID, f.serverID, f.serviceID)
	_, err = pool.Exec(context.Background(), `
		INSERT INTO alerts (rule_id, server_id, service_id, metric, severity, title, status)
		VALUES ($1, $2, $3, 'service_down', 'critical', 'minecraft durdu', 'open')
	`, svcRuleID, f.serverID, f.serviceID)
	assertSQLState(t, err, pgUniqueViolation)
}

func TestChecksAndDeleteCascades(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	f := setupFixture(t, pool)
	ctx := context.Background()

	// Uppercase email rejected.
	_, err := pool.Exec(ctx, `INSERT INTO users (email, password_hash, display_name) VALUES ('UPPER@test', 'h', 'U')`)
	assertSQLState(t, err, pgCheckViolation)

	// invite_links used_count > max_uses rejected.
	_, err = pool.Exec(ctx, `
		INSERT INTO invite_links (server_id, role_id, code_hash, expires_at, max_uses, used_count, created_by)
		VALUES ($1, $2, 'hash1', now() + interval '1 day', 1, 2, $3)
	`, f.serverID, viewerRoleID, f.user1ID)
	assertSQLState(t, err, pgCheckViolation)

	// notification_preferences half-set quiet hours rejected.
	_, err = pool.Exec(ctx, `
		INSERT INTO notification_preferences (user_id, server_id, quiet_start, quiet_end)
		VALUES ($1, NULL, '23:00', NULL)
	`, f.user1ID)
	assertSQLState(t, err, pgCheckViolation)

	// Metric alert rule missing threshold rejected.
	_, err = pool.Exec(ctx, `
		INSERT INTO alert_rules (server_id, metric, operator, threshold, duration_s, severity, enabled)
		VALUES ($1, 'cpu', 'gt', NULL, 300, 'warning', true)
	`, f.serverID)
	assertSQLState(t, err, pgCheckViolation)

	// Audit log survives server deletion with server_id = NULL, while services/members cascade.
	auditID := uuid.New()
	mustExec(t, pool, `
		INSERT INTO audit_logs (id, actor_user_id, server_id, action, result)
		VALUES ($1, $2, $3, 'server.create', 'success')
	`, auditID, f.user1ID, f.serverID)

	mustExec(t, pool, `DELETE FROM servers WHERE id = $1`, f.serverID)

	var count int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM services WHERE server_id = $1`, f.serverID).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 0 {
		t.Errorf("services remaining after server delete = %d, want 0", count)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM server_members WHERE server_id = $1`, f.serverID).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 0 {
		t.Errorf("server_members remaining after server delete = %d, want 0", count)
	}
	var serverID *uuid.UUID
	if err := pool.QueryRow(ctx, `SELECT server_id FROM audit_logs WHERE id = $1`, auditID).Scan(&serverID); err != nil {
		t.Fatal(err)
	}
	if serverID != nil {
		t.Errorf("audit_logs.server_id after server delete = %v, want nil", serverID)
	}
}
