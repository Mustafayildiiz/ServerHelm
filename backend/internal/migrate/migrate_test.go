package migrate_test

import (
	"context"
	"reflect"
	"slices"
	"sort"
	"strings"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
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
	"member_permissions",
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
		"service.start", "service.stop", "service.view", "terminal.open",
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
			"alert.ack", "alert.manage", "audit.read",
			"command.history", "logs.read", "member.manage",
			"report.view", "server.view", "service.restart",
			"service.start", "service.stop", "service.view",
		},
		"operator": {
			"alert.ack", "logs.read", "server.view", "service.restart",
			"service.start", "service.stop", "service.view",
		},
		"viewer": {"server.view", "service.view"},
	}
	if !reflect.DeepEqual(gotMatrix, wantMatrix) {
		t.Fatalf("matrix = %#v\nwant   = %#v", gotMatrix, wantMatrix)
	}
}

// steps before and after the migration that moves permissions from roles to members.
const migrationsBeforeMemberPermissions = 3

// TestMemberPermissionsMigration compares what everyone may do on every service and on
// the server before and after the migration, and after going back.
func TestMemberPermissionsMigration(t *testing.T) {
	t.Parallel()
	pool, schema := testdb.OpenEmpty(t)
	ctx := context.Background()
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	texts := func(sql string, args ...any) []string {
		t.Helper()
		rows, err := pool.Query(ctx, sql, args...)
		if err != nil {
			t.Fatal(err)
		}
		out, err := pgx.CollectRows(rows, pgx.RowTo[string])
		if err != nil {
			t.Fatal(err)
		}
		return out
	}
	if err := migrate.Steps(ctx, pool, schema, migrationsBeforeMemberPermissions); err != nil {
		t.Fatal(err)
	}

	server := uuid.New()
	users := map[string]uuid.UUID{}
	for _, name := range []string{"owner", "admin", "operator", "bare", "viewer"} {
		users[name] = uuid.New()
		exec(`INSERT INTO users (id, email, password_hash, display_name) VALUES ($1, $2, 'h', $2)`, users[name], name)
	}
	exec(`INSERT INTO servers (id, name, owner_id) VALUES ($1, 'Ev', $2)`, server, users["owner"])
	for name, role := range map[string]string{"owner": "owner", "admin": "admin", "operator": "operator", "bare": "operator", "viewer": "viewer"} {
		exec(`INSERT INTO server_members (server_id, user_id, role_id) SELECT $1, $2, id FROM roles WHERE name = $3`, server, users[name], role)
	}
	services := map[string]uuid.UUID{"minecraft": uuid.New(), "jellyfin": uuid.New()}
	for name, id := range services {
		exec(`INSERT INTO services (id, server_id, external_ref, name, kind, image, status) VALUES ($1, $2, $3, $3, 'container', 'i', 'running')`, id, server, name)
	}
	grant := func(user, service string, start, logs bool) {
		exec(`INSERT INTO service_permissions (server_member_id, service_id, can_start, can_logs)
			SELECT id, $2, $3, $4 FROM server_members WHERE user_id = $1`, users[user], services[service], start, logs)
	}
	grant("operator", "minecraft", true, true)
	grant("operator", "jellyfin", false, false)
	grant("viewer", "minecraft", true, false) // left over; it has no effect
	for role, uses := range map[string]int{"operator": 0, "viewer": 0, "admin": 0} {
		exec(`INSERT INTO invite_links (server_id, role_id, code_hash, expires_at, max_uses, used_count, created_by)
			SELECT $1, id, $2, now() + interval '1 day', 1, $3, $4 FROM roles WHERE name = $2`, server, role, uses, users["owner"])
	}
	exec(`INSERT INTO invite_links (server_id, role_id, code_hash, expires_at, max_uses, used_count, created_by)
		SELECT $1, id, 'used up', now() + interval '1 day', 1, 1, $2 FROM roles WHERE name = 'operator'`, server, users["owner"])

	want := map[string][]string{
		"admin": {
			"alert.ack", "alert.manage", "audit.read", "command.history", "logs.read", "member.manage",
			"report.view", "service.restart", "service.start", "service.stop",
		},
		"operator": {"alert.ack", "logs.read minecraft", "service.start minecraft"},
		"bare":     {"alert.ack"},
		"viewer":   {},
		"owner":    {}, // may do everything without rows
	}
	held := func(name string) []string {
		return texts(`
			SELECT p.code FROM member_permissions mp JOIN server_members m ON m.id = mp.server_member_id JOIN permissions p ON p.id = mp.permission_id WHERE m.user_id = $1
			UNION ALL SELECT f.code || ' ' || s.name FROM service_permissions sp JOIN server_members m ON m.id = sp.server_member_id JOIN services s ON s.id = sp.service_id,
				LATERAL (VALUES ('service.start', sp.can_start), ('service.stop', sp.can_stop), ('service.restart', sp.can_restart), ('logs.read', sp.can_logs)) f(code, held)
				WHERE m.user_id = $1 AND f.held
			ORDER BY 1`, users[name])
	}
	if err := migrate.Steps(ctx, pool, schema, 1); err != nil {
		t.Fatal(err)
	}
	for name, codes := range want {
		if got := held(name); !slices.Equal(got, codes) {
			t.Errorf("%s holds %v, want %v", name, got, codes)
		}
	}
	if got := texts(`SELECT code_hash FROM invite_links WHERE revoked_at IS NOT NULL`); !slices.Equal(got, []string{"operator"}) {
		t.Errorf("revoked invites = %v, want only the usable one for operators", got)
	}
	if got := texts(`SELECT id::text FROM service_permissions`); len(got) != 1 {
		t.Errorf("%d service rows are left, want 1", len(got))
	}

	// Back: nobody may do more than before.
	set := func(name string, codes ...string) {
		exec(`DELETE FROM member_permissions WHERE server_member_id IN (SELECT id FROM server_members WHERE user_id = $1)`, users[name])
		exec(`INSERT INTO member_permissions SELECT m.id, p.id FROM server_members m, permissions p WHERE m.user_id = $1 AND p.code = ANY($2)`, users[name], codes)
	}
	set("bare", "service.stop", "alert.ack")
	set("viewer", "service.stop", "report.view")
	exec(`INSERT INTO users (id, email, password_hash, display_name) VALUES ($1, 'limited', 'h', 'limited')`, services["minecraft"])
	users["limited"] = services["minecraft"]
	exec(`INSERT INTO server_members (server_id, user_id, role_id) SELECT $1, $2, id FROM roles WHERE name = 'admin'`, server, users["limited"])
	set("limited", "service.start", "alert.ack", "member.manage")
	if err := migrate.Steps(ctx, pool, schema, -1); err != nil {
		t.Fatal(err)
	}
	got := map[string]string{}
	for name, user := range users {
		flags := texts(`SELECT s.name || CASE WHEN sp.can_start THEN ' start' ELSE '' END || CASE WHEN sp.can_stop THEN ' stop' ELSE '' END || CASE WHEN sp.can_logs THEN ' logs' ELSE '' END
			FROM service_permissions sp JOIN server_members m ON m.id = sp.server_member_id JOIN services s ON s.id = sp.service_id WHERE m.user_id = $1 ORDER BY 1`, user)
		got[name] = strings.Join(append(texts(`SELECT r.name FROM server_members m JOIN roles r ON r.id = m.role_id WHERE m.user_id = $1`, user), flags...), ", ")
	}
	if want := map[string]string{
		"owner": "owner", "admin": "admin", "operator": "operator, minecraft start logs", "bare": "operator, jellyfin stop, minecraft stop",
		"viewer": "viewer", "limited": "operator, jellyfin start, minecraft start",
	}; !reflect.DeepEqual(got, want) {
		t.Errorf("after going back = %v, want %v", got, want)
	}
}
