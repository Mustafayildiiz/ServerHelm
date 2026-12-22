package migrate_test

import (
	"context"
	"reflect"
	"sort"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/migrate"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/testdb"
)

var expectedTables = []string{
	"agents",
	"ai_requests",
	"alert_rules",
	"alerts",
	"audit_logs",
	"backup_runs",
	"backups",
	"command_results",
	"commands",
	"device_tokens",
	"invite_links",
	"metric_rollups",
	"metric_samples",
	"notification_preferences",
	"notifications",
	"permissions",
	"refresh_tokens",
	"role_permissions",
	"roles",
	"schedules",
	"server_members",
	"server_status_events",
	"servers",
	"service_events",
	"service_permissions",
	"services",
	"user_tokens",
	"users",
}

func listAppTables(t *testing.T, pool *pgxpool.Pool, schema string) []string {
	t.Helper()
	rows, err := pool.Query(context.Background(), `
		SELECT table_name
		FROM information_schema.tables
		WHERE table_schema = $1
		  AND table_type = 'BASE TABLE'
		  AND table_name <> 'schema_migrations'
		ORDER BY table_name
	`, schema)
	if err != nil {
		t.Fatalf("list tables: %v", err)
	}
	defer rows.Close()

	var tables []string
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			t.Fatalf("scan table name: %v", err)
		}
		tables = append(tables, name)
	}
	if err := rows.Err(); err != nil {
		t.Fatalf("iterate tables: %v", err)
	}
	return tables
}

func TestMigrationsUpDownUp(t *testing.T) {
	t.Parallel()
	pool, schema := testdb.OpenEmpty(t)
	ctx := context.Background()

	if err := migrate.Up(ctx, pool, schema); err != nil {
		t.Fatalf("first Up: %v", err)
	}
	got := listAppTables(t, pool, schema)
	if !reflect.DeepEqual(got, expectedTables) {
		t.Fatalf("tables after first Up (%d) = %v, want (%d) %v", len(got), got, len(expectedTables), expectedTables)
	}

	if err := migrate.Down(ctx, pool, schema); err != nil {
		t.Fatalf("Down: %v", err)
	}
	if got := listAppTables(t, pool, schema); len(got) != 0 {
		t.Fatalf("tables after Down = %v, want empty", got)
	}

	if err := migrate.Up(ctx, pool, schema); err != nil {
		t.Fatalf("second Up: %v", err)
	}
	got = listAppTables(t, pool, schema)
	if !reflect.DeepEqual(got, expectedTables) {
		t.Fatalf("tables after second Up (%d) = %v, want (%d) %v", len(got), got, len(expectedTables), expectedTables)
	}
}

func TestRolesAndPermissionsMatrix(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	q := repository.New(pool)
	ctx := context.Background()

	roles, err := q.ListRoles(ctx)
	if err != nil {
		t.Fatalf("ListRoles: %v", err)
	}
	wantRoles := map[string]uuid.UUID{
		"owner":    uuid.MustParse("00000000-0000-0000-0000-000000000001"),
		"admin":    uuid.MustParse("00000000-0000-0000-0000-000000000002"),
		"operator": uuid.MustParse("00000000-0000-0000-0000-000000000003"),
		"viewer":   uuid.MustParse("00000000-0000-0000-0000-000000000004"),
	}
	if len(roles) != len(wantRoles) {
		t.Fatalf("got %d roles, want %d", len(roles), len(wantRoles))
	}
	for _, r := range roles {
		if wantRoles[r.Name] != r.ID {
			t.Errorf("role %s id = %s, want %s", r.Name, r.ID, wantRoles[r.Name])
		}
	}

	perms, err := q.ListPermissions(ctx)
	if err != nil {
		t.Fatalf("ListPermissions: %v", err)
	}
	wantPermCodes := []string{
		"ai.summary", "alert.ack", "alert.manage", "audit.read",
		"backup.run", "command.history", "logs.read", "member.manage",
		"report.view", "server.manage", "server.view", "service.restart",
		"service.start", "service.stop", "service.view",
	}
	gotPermCodes := make([]string, len(perms))
	for i, p := range perms {
		gotPermCodes[i] = p.Code
	}
	if !reflect.DeepEqual(gotPermCodes, wantPermCodes) {
		t.Fatalf("permissions = %v, want %v", gotPermCodes, wantPermCodes)
	}

	rows, err := q.ListRolePermissionMatrix(ctx)
	if err != nil {
		t.Fatalf("ListRolePermissionMatrix: %v", err)
	}
	gotMatrix := make(map[string][]string)
	for _, row := range rows {
		gotMatrix[row.RoleName] = append(gotMatrix[row.RoleName], row.PermissionCode)
	}
	for k := range gotMatrix {
		sort.Strings(gotMatrix[k])
	}

	wantMatrix := map[string][]string{
		"owner": wantPermCodes,
		"admin": {
			"ai.summary", "alert.ack", "alert.manage", "audit.read",
			"backup.run", "command.history", "logs.read", "member.manage",
			"report.view", "server.view", "service.restart",
			"service.start", "service.stop", "service.view",
		},
		// Operator's per-service permissions must NOT be in role_permissions.
		"operator": {"alert.ack", "server.view", "service.view"},
		"viewer":   {"server.view", "service.view"},
	}
	if !reflect.DeepEqual(gotMatrix, wantMatrix) {
		t.Fatalf("matrix = %#v\nwant   = %#v", gotMatrix, wantMatrix)
	}
}
