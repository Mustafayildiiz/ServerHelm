// Package seed loads deterministic development data (users, server, services,
// alert rules, and operator permissions) described in docs/12-kurulum-ve-yayin.md.
package seed

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/password"
)

// DevPassword is the shared development password for all seeded users.
// It is rejected in production because Run refuses APP_ENV=production.
const DevPassword = "ServerHelmDev123!"

const (
	roleOwnerID    = "00000000-0000-0000-0000-000000000001"
	roleAdminID    = "00000000-0000-0000-0000-000000000002"
	roleOperatorID = "00000000-0000-0000-0000-000000000003"
	roleViewerID   = "00000000-0000-0000-0000-000000000004"

	userOwnerID    = "10000000-0000-0000-0000-000000000001"
	userAdminID    = "10000000-0000-0000-0000-000000000002"
	userOperatorID = "10000000-0000-0000-0000-000000000003"
	userViewerID   = "10000000-0000-0000-0000-000000000004"

	serverHomeID = "20000000-0000-0000-0000-000000000001"

	memberOwnerID    = "30000000-0000-0000-0000-000000000001"
	memberAdminID    = "30000000-0000-0000-0000-000000000002"
	memberOperatorID = "30000000-0000-0000-0000-000000000003"
	memberViewerID   = "30000000-0000-0000-0000-000000000004"

	serviceMinecraftID = "40000000-0000-0000-0000-000000000001"
	serviceJellyfinID  = "40000000-0000-0000-0000-000000000002"
	serviceNextcloudID = "40000000-0000-0000-0000-000000000003"
)

// ErrProductionForbidden is returned when seed is invoked in production mode.
var ErrProductionForbidden = errors.New("seed cannot run when APP_ENV=production")

// Run inserts development seed data idempotently inside a single transaction.
func Run(ctx context.Context, pool *pgxpool.Pool, appEnv string) error {
	if appEnv == "production" {
		return ErrProductionForbidden
	}
	if pool == nil {
		return errors.New("database pool is required")
	}

	pwHash, err := password.Hash(DevPassword)
	if err != nil {
		return fmt.Errorf("hash dev password: %w", err)
	}

	tx, err := pool.Begin(ctx)
	if err != nil {
		return fmt.Errorf("begin seed tx: %w", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()

	verifiedAt := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)

	users := []struct {
		id    string
		email string
		name  string
	}{
		{userOwnerID, "sahip@serverhelm.test", "Mustafa Yıldız"},
		{userAdminID, "yonetici@serverhelm.test", "Levent Yıldız"},
		{userOperatorID, "operator@serverhelm.test", "Emre Tiryaki"},
		{userViewerID, "izleyici@serverhelm.test", "Akif Güneş"},
	}
	for _, u := range users {
		if _, err := tx.Exec(ctx, `
			INSERT INTO users (id, email, password_hash, display_name, status, email_verified_at)
			VALUES ($1, $2, $3, $4, 'active', $5)
			ON CONFLICT DO NOTHING
		`, u.id, u.email, pwHash, u.name, verifiedAt); err != nil {
			return fmt.Errorf("seed user %s: %w", u.email, err)
		}
	}

	if _, err := tx.Exec(ctx, `
		INSERT INTO servers (id, name, description, owner_id, status)
		VALUES ($1, 'Ev Sunucusu', 'Salondaki mini PC', $2, 'pending')
		ON CONFLICT DO NOTHING
	`, serverHomeID, userOwnerID); err != nil {
		return fmt.Errorf("seed server: %w", err)
	}

	members := []struct {
		id     string
		userID string
		roleID string
	}{
		{memberOwnerID, userOwnerID, roleOwnerID},
		{memberAdminID, userAdminID, roleAdminID},
		{memberOperatorID, userOperatorID, roleOperatorID},
		{memberViewerID, userViewerID, roleViewerID},
	}
	for _, m := range members {
		var invitedBy *string
		if m.userID != userOwnerID {
			owner := userOwnerID
			invitedBy = &owner
		}
		if _, err := tx.Exec(ctx, `
			INSERT INTO server_members (id, server_id, user_id, role_id, invited_by)
			VALUES ($1, $2, $3, $4, $5)
			ON CONFLICT DO NOTHING
		`, m.id, serverHomeID, m.userID, m.roleID, invitedBy); err != nil {
			return fmt.Errorf("seed member %s: %w", m.userID, err)
		}
	}

	services := []struct {
		id       string
		name     string
		kind     string
		image    string
		memLimit *int64
	}{
		{serviceMinecraftID, "minecraft", "game_server", "itzg/minecraft-server", int64Ptr(2 * 1024 * 1024 * 1024)},
		{serviceJellyfinID, "jellyfin", "container", "jellyfin/jellyfin", nil},
		{serviceNextcloudID, "nextcloud", "container", "nextcloud", int64Ptr(1 * 1024 * 1024 * 1024)},
	}
	for _, s := range services {
		if _, err := tx.Exec(ctx, `
			INSERT INTO services (id, server_id, external_ref, name, kind, image, mem_limit_bytes, status)
			VALUES ($1, $2, $3, $3, $4, $5, $6, 'stopped')
			ON CONFLICT DO NOTHING
		`, s.id, serverHomeID, s.name, s.kind, s.image, s.memLimit); err != nil {
			return fmt.Errorf("seed service %s: %w", s.name, err)
		}
	}

	// Permissions from docs/12-kurulum-ve-yayin.md: the admin and the viewer have those of
	// their preset; the operator has alert.ack and, on selected services,
	// minecraft: start + stop + logs | jellyfin: stop | nextcloud: none.
	if _, err := tx.Exec(ctx, `
		INSERT INTO member_permissions (server_member_id, permission_id)
		SELECT sm.id, p.id
		FROM server_members sm
		JOIN role_permissions rp ON rp.role_id = sm.role_id
		JOIN permissions p ON p.id = rp.permission_id
		WHERE (sm.id = $1 AND p.code NOT IN ('server.view', 'service.view')) OR (sm.id = $2 AND p.code = 'alert.ack')
		ON CONFLICT DO NOTHING
	`, memberAdminID, memberOperatorID); err != nil {
		return fmt.Errorf("seed member permissions: %w", err)
	}
	perms := []struct {
		id         string
		serviceID  string
		canStart   bool
		canStop    bool
		canRestart bool
		canLogs    bool
	}{
		{"50000000-0000-0000-0000-000000000001", serviceMinecraftID, true, true, false, true},
		{"50000000-0000-0000-0000-000000000002", serviceJellyfinID, false, true, false, false},
	}
	for _, p := range perms {
		if _, err := tx.Exec(ctx, `
			INSERT INTO service_permissions (id, server_member_id, service_id, can_start, can_stop, can_restart, can_logs)
			VALUES ($1, $2, $3, $4, $5, $6, $7)
			ON CONFLICT DO NOTHING
		`, p.id, memberOperatorID, p.serviceID, p.canStart, p.canStop, p.canRestart, p.canLogs); err != nil {
			return fmt.Errorf("seed service permission %s: %w", p.serviceID, err)
		}
	}

	// 6 default alert rules from docs/moduller/uyarilar-ve-bildirimler.md.
	rules := []struct {
		id        string
		metric    string
		operator  *string
		threshold *float32
		durationS int
		severity  string
		enabled   bool
	}{
		{"60000000-0000-0000-0000-000000000001", "cpu", strPtr("gt"), float32Ptr(90), 300, "warning", true},
		{"60000000-0000-0000-0000-000000000002", "mem", strPtr("gt"), float32Ptr(85), 300, "warning", true},
		{"60000000-0000-0000-0000-000000000003", "disk", strPtr("gt"), float32Ptr(90), 300, "critical", true},
		{"60000000-0000-0000-0000-000000000004", "temp", strPtr("gt"), float32Ptr(75), 300, "warning", false},
		{"60000000-0000-0000-0000-000000000005", "agent_offline", nil, nil, 120, "critical", true},
		{"60000000-0000-0000-0000-000000000006", "service_down", nil, nil, 10, "critical", true},
	}
	for _, r := range rules {
		id := uuid.MustParse(r.id)
		if _, err := tx.Exec(ctx, `
			INSERT INTO alert_rules (id, server_id, service_id, metric, operator, threshold, duration_s, severity, enabled, created_by)
			VALUES ($1, $2, NULL, $3, $4, $5, $6, $7, $8, $9)
			ON CONFLICT DO NOTHING
		`, id, serverHomeID, r.metric, r.operator, r.threshold, r.durationS, r.severity, r.enabled, userOwnerID); err != nil {
			return fmt.Errorf("seed alert rule %s: %w", r.metric, err)
		}
	}

	if err := tx.Commit(ctx); err != nil {
		return fmt.Errorf("commit seed tx: %w", err)
	}
	return nil
}

func int64Ptr(v int64) *int64       { return &v }
func strPtr(v string) *string       { return &v }
func float32Ptr(v float32) *float32 { return &v }
