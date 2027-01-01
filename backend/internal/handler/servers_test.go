package handler_test

import (
	"context"
	"encoding/json"
	"net/url"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
)

func list(values ...any) []any {
	return append([]any{}, values...)
}

// ownerCapabilities are all permissions, in the order of docs/06-kimlik-ve-yetki.md.
var ownerCapabilities = list("server.view", "server.manage", "service.view", "service.start", "service.stop", "service.restart",
	"logs.read", "command.history", "member.manage", "terminal.open", "alert.manage", "alert.ack", "report.view", "audit.read", "backup.run", "ai.summary")

func (e *env) query(dst any, sql string, args ...any) {
	e.t.Helper()
	if err := e.pool.QueryRow(context.Background(), sql, args...).Scan(dst); err != nil {
		e.t.Fatalf("%s: %v", sql, err)
	}
}

func (e *env) service(serverID, name, status string) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO services (id, server_id, external_ref, name, kind, image, status) VALUES ($1, $2, $3, $3, 'container', 'image', $4)`, id, serverID, name, status)
	return id
}

func (e *env) alert(serverID, status string) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO alerts (id, server_id, metric, severity, title, status) VALUES ($1, $2, 'cpu', 'warning', 'CPU %92', $3)`, id, serverID, status)
	return id
}

// auditRow is an audit record as the module document describes it.
type auditRow struct {
	Actor, Server, Target    *string
	Action, Result, Type, IP string
	Metadata                 obj
	CreatedAt                time.Time
}

func (e *env) auditRows(where string, args ...any) []auditRow {
	e.t.Helper()
	rows, err := e.pool.Query(context.Background(), `
		SELECT actor_user_id::text, server_id::text, target_id::text, action, result, coalesce(target_type, ''),
		       coalesce(host(ip), ''), metadata, created_at
		FROM audit_logs WHERE `+where+` ORDER BY created_at, action`, args...)
	if err != nil {
		e.t.Fatal(err)
	}
	defer rows.Close()
	var out []auditRow
	for rows.Next() {
		var a auditRow
		var metadata []byte
		if err := rows.Scan(&a.Actor, &a.Server, &a.Target, &a.Action, &a.Result, &a.Type, &a.IP, &metadata, &a.CreatedAt); err != nil {
			e.t.Fatal(err)
		}
		if err := json.Unmarshal(metadata, &a.Metadata); err != nil {
			e.t.Fatal(err)
		}
		a.CreatedAt = a.CreatedAt.UTC()
		out = append(out, a)
	}
	if err := rows.Err(); err != nil {
		e.t.Fatal(err)
	}
	return out
}

func TestCreateServer(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")

	v := e.doFrom("192.0.2.5", "POST", "/api/v1/servers", owner.access, obj{"name": "  Ev Sunucusu ", "description": " Salondaki mini PC "}).want(201).json()
	id, _ := v["id"].(string)
	want := obj{
		"id": id, "name": "Ev Sunucusu", "description": "Salondaki mini PC", "status": "pending", "health": "pending",
		"last_seen_at": nil, "booted_at": nil, "os_info": nil, "agent_version": nil, "agent_paired": false,
		"my_role": "owner", "capabilities": ownerCapabilities, "assignable_roles": list("admin", "operator", "viewer"),
		"open_alert_count": 0.0, "service_count": 0.0, "member_count": 1.0, "latest_metrics": nil, "system": nil, "terminal": "disabled",
		"created_at": "2026-01-31T12:00:00Z",
	}
	if !reflect.DeepEqual(v, want) {
		t.Errorf("server =\n%v, want\n%v", v, want)
	}
	if got := e.do("GET", "/api/v1/servers/"+id, owner.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("GET = %v", got)
	}

	if n := e.count(`SELECT count(*) FROM servers s JOIN server_members m ON m.server_id = s.id JOIN roles r ON r.id = m.role_id
		WHERE s.id = $1 AND s.owner_id = $2 AND m.user_id = $2 AND r.name = 'owner' AND m.created_at = $3`, id, owner.userID, e.clk.Now()); n != 1 {
		t.Error("owner membership is missing")
	}

	// The table in docs/moduller/uyarilar-ve-bildirimler.md.
	var rules []byte
	e.query(&rules, `SELECT jsonb_agg(jsonb_build_array(metric, operator, threshold, duration_s, severity, enabled) ORDER BY metric)
		FROM alert_rules WHERE server_id = $1 AND service_id IS NULL AND created_by = $2 AND created_at = $3`, id, owner.userID, e.clk.Now())
	var got []any
	if err := json.Unmarshal(rules, &got); err != nil {
		t.Fatal(err)
	}
	wantRules := list(
		list("agent_offline", nil, nil, 120.0, "critical", true),
		list("cpu", "gt", 90.0, 300.0, "warning", true),
		list("disk", "gt", 90.0, 300.0, "critical", true),
		list("mem", "gt", 85.0, 300.0, "warning", true),
		list("service_down", nil, nil, 10.0, "critical", true),
		list("temp", "gt", 75.0, 300.0, "warning", false),
	)
	if !reflect.DeepEqual(got, wantRules) {
		t.Errorf("default rules =\n%v, want\n%v", got, wantRules)
	}

	wantAudit := []auditRow{{
		Actor: &owner.userID, Server: &id, Target: &id, Action: "server.created", Result: "success", Type: "server",
		IP: "192.0.2.5", Metadata: obj{"name": "Ev Sunucusu"}, CreatedAt: e.clk.Now(),
	}}
	if rows := e.auditRows("true"); !reflect.DeepEqual(rows, wantAudit) {
		t.Errorf("audit = %+v", rows)
	}
}

func TestServerValidation(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	path := "/api/v1/servers/" + id

	for _, tt := range []struct {
		field string
		value any
	}{
		{"name", "  "}, {"name", strings.Repeat("ş", 61)}, {"name", "a\x00b"},
		{"description", strings.Repeat("ş", 201)}, {"description", "a\x00b"},
	} {
		body := obj{"name": "Ev"}
		body[tt.field] = tt.value
		e.do("POST", "/api/v1/servers", owner.access, body).wantField(tt.field)
		e.do("PATCH", path, owner.access, obj{tt.field: tt.value}).wantField(tt.field)
	}
	e.do("POST", "/api/v1/servers", owner.access, obj{}).wantField("name")
	e.do("PATCH", path, owner.access, obj{"name": nil}).wantField("name")
	for _, body := range []any{nil, "text", obj{"name": 5}, obj{"description": 5}} {
		e.do("POST", "/api/v1/servers", owner.access, body).wantError(400, "bad_request")
		e.do("PATCH", path, owner.access, body).wantError(400, "bad_request")
	}
	for _, method := range []string{"GET", "PATCH", "DELETE"} {
		e.do(method, "/api/v1/servers/not-a-uuid", owner.access, obj{}).wantError(400, "bad_request")
	}
	if n := e.count(`SELECT count(*) FROM servers WHERE name = 'Ev' AND description IS NULL`); n != 1 || len(e.auditRows("true")) != 1 {
		t.Error("rejected requests had side effects")
	}

	limits := obj{"name": strings.Repeat("ş", 60), "description": strings.Repeat("ş", 200)}
	e.do("POST", "/api/v1/servers", owner.access, limits).want(201)
}

func TestServerFields(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev Sunucusu")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)
	now := e.clk.Now()
	e.exec(`UPDATE servers SET status = 'online', last_seen_at = $2, booted_at = $3, os_info = 'Ubuntu 24.04' WHERE id = $1`,
		id, now, now.Add(-12*24*time.Hour))
	// Only the active agent counts, not a revoked one.
	e.exec(`INSERT INTO agents (server_id, token_hash, pairing_secret_hash, pairing_expires_at, version, revoked_at) VALUES ($1, 'old', 'x', $2, '0.0.9', $2), ($1, 'new', 'y', $2, '0.1.0', NULL)`, id, now)
	for ts, cpu := range map[time.Time]float64{now.Add(-time.Minute): 99, now: 34} {
		e.exec(`INSERT INTO metric_samples (server_id, ts, cpu_pct, mem_pct, disk_pct, temp_c, net_rx_bps, net_tx_bps) VALUES ($1, $2, $3, 61.2, 72, 54.5, 1, 1)`, id, ts, cpu)
	}
	e.service(id, "minecraft", "running")
	e.service(id, "jellyfin", "stopped")
	e.service(id, "old", "missing")
	for _, status := range []string{"open", "acknowledged", "resolved"} {
		e.alert(id, status)
	}

	want := obj{
		"id": id, "name": "Ev Sunucusu", "description": nil, "status": "online", "health": "warning",
		"last_seen_at": "2026-01-31T12:00:00Z", "booted_at": "2026-01-19T12:00:00Z", "os_info": "Ubuntu 24.04", "agent_version": "0.1.0", "agent_paired": true,
		"my_role": "owner", "capabilities": ownerCapabilities, "assignable_roles": list("admin", "operator", "viewer"),
		"open_alert_count": 2.0, "service_count": 2.0, "member_count": 2.0,
		"latest_metrics": obj{"ts": "2026-01-31T12:00:00Z", "cpu_pct": 34.0, "mem_pct": 61.2, "disk_pct": 72.0, "temp_c": 54.5},
		"system":         obj{"ping_ms": nil, "power": nil, "mem_used_bytes": nil, "mem_total_bytes": nil, "disk_used_bytes": nil, "disk_total_bytes": nil, "reboot_required": nil, "net_rx_bps": 1.0, "net_tx_bps": 1.0},
		"terminal":       "disabled",
		"created_at":     "2026-01-31T12:00:00Z",
	}
	path := "/api/v1/servers/" + id
	if got := e.do("GET", path, owner.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("server =\n%v, want\n%v", got, want)
	}

	// Another member sees the same server through their own role.
	want["my_role"], want["terminal"] = "operator", nil
	want["capabilities"] = list("server.view", "service.view", "alert.ack")
	want["assignable_roles"] = list()
	if got := e.do("GET", path, operator.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("server as operator =\n%v, want\n%v", got, want)
	}

	// Metrics stay while offline, and a missing sensor is null.
	e.exec(`UPDATE servers SET status = 'offline'`)
	e.exec(`UPDATE metric_samples SET temp_c = NULL`)
	got := e.do("GET", path, owner.access, nil).want(200).json()
	metrics, _ := got["latest_metrics"].(obj)
	if temp, present := metrics["temp_c"]; got["health"] != "offline" || !present || temp != nil {
		t.Errorf("offline server = %v", got)
	}
}

func TestListServers(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	other := e.registerVerified("b@serverhelm.test")
	add := func(name, status string) string {
		e.clk.Advance(time.Second)
		id := e.createServer(owner, name)
		e.exec(`UPDATE servers SET status = $2 WHERE id = $1`, id, status)
		return id
	}
	add("Ofis %50", "online")
	e.alert(add("IŞIK Arşivi", "online"), "acknowledged")
	offline := add("Yedek_NAS", "offline")
	e.alert(offline, "open") // offline wins over an open alert
	add("Yeni ışıklar", "pending")
	e.createServer(other, "Komşu")

	for _, tt := range []struct {
		q, health string
		want      []any
	}{
		{"", "", list("Yeni ışıklar", "Yedek_NAS", "IŞIK Arşivi", "Ofis %50")}, // newest first
		{"", "ok", list("Ofis %50")},
		{"", "warning", list("IŞIK Arşivi")},
		{"", "offline", list("Yedek_NAS")},
		{"", "pending", list("Yeni ışıklar")},
		{" yedek ", "", list("Yedek_NAS")},
		{"ışık", "", list("Yeni ışıklar", "IŞIK Arşivi")},
		{"IŞIK", "", list("Yeni ışıklar", "IŞIK Arşivi")},
		{"işik", "warning", list("IŞIK Arşivi")},
		{"OFİS", "", list("Ofis %50")},
		{"%", "", list("Ofis %50")}, // no wildcards
		{"_", "", list("Yedek_NAS")},
		{"Komşu", "", list()}, // someone else's server
		{"yedek", "ok", list()},
	} {
		query := url.Values{"q": {tt.q}, "health": {tt.health}}.Encode()
		v := e.do("GET", "/api/v1/servers?"+query, owner.access, nil).want(200).json()
		names := list()
		items, ok := v["items"].([]any)
		for _, item := range items {
			names = append(names, item.(obj)["name"])
		}
		if !ok || len(v) != 1 || !reflect.DeepEqual(names, tt.want) {
			t.Errorf("q=%q health=%q: %v, want %v", tt.q, tt.health, names, tt.want)
		}
	}

	item := e.do("GET", "/api/v1/servers?q=nas", owner.access, nil).want(200).json()["items"].([]any)[0]
	if single := e.do("GET", "/api/v1/servers/"+offline, owner.access, nil).want(200).json(); !reflect.DeepEqual(item, single) {
		t.Errorf("list item = %v, want %v", item, single)
	}
	for _, query := range []string{"health=online", "health=OK", "q=%00", "q=%ff"} {
		e.do("GET", "/api/v1/servers?"+query, owner.access, nil).wantError(400, "bad_request")
	}

	newcomer := e.registerVerified("c@serverhelm.test")
	if r := e.do("GET", "/api/v1/servers", newcomer.access, nil).want(200); strings.TrimSpace(string(r.body)) != `{"items":[]}` {
		t.Errorf("empty list = %s", r.body)
	}
}

func TestUpdateServer(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	untouched := e.createServer(owner, "Diğer")

	for _, tt := range []struct {
		body              obj
		name, description any
		changes           obj // nil when nothing is recorded
	}{
		{obj{"description": " Salon "}, "Ev", "Salon", obj{"description": obj{"old": nil, "new": "Salon"}}},
		{obj{"name": "Yazlık", "description": "Salon"}, "Yazlık", "Salon", obj{"name": obj{"old": "Ev", "new": "Yazlık"}}},
		{obj{}, "Yazlık", "Salon", nil},
		{obj{"name": " Yazlık ", "status": "online"}, "Yazlık", "Salon", nil},
		{obj{"description": nil}, "Yazlık", nil, obj{"description": obj{"old": "Salon", "new": nil}}},
		{obj{"description": "  "}, "Yazlık", nil, nil},
		{obj{"name": "Ev", "description": "Kiler"}, "Ev", "Kiler",
			obj{"name": obj{"old": "Yazlık", "new": "Ev"}, "description": obj{"old": nil, "new": "Kiler"}}},
	} {
		e.clk.Advance(time.Second)
		v := e.doFrom("192.0.2.6", "PATCH", "/api/v1/servers/"+id, owner.access, tt.body).want(200).json()
		if v["id"] != id || v["name"] != tt.name || v["description"] != tt.description || v["status"] != "pending" {
			t.Errorf("PATCH %v = %v", tt.body, v)
		}
		rows := e.auditRows("action = 'server.updated' AND created_at = $1", e.clk.Now())
		if tt.changes == nil {
			if len(rows) != 0 {
				t.Errorf("PATCH %v changed nothing but was audited: %+v", tt.body, rows)
			}
			continue
		}
		want := []auditRow{{
			Actor: &owner.userID, Server: &id, Target: &id, Action: "server.updated", Result: "success", Type: "server",
			IP: "192.0.2.6", Metadata: obj{"name": tt.name, "changes": tt.changes}, CreatedAt: e.clk.Now(),
		}}
		if !reflect.DeepEqual(rows, want) {
			t.Errorf("PATCH %v audit = %+v, want %+v", tt.body, rows, want)
		}
	}
	if v := e.do("GET", "/api/v1/servers/"+untouched, owner.access, nil).want(200).json(); v["name"] != "Diğer" || v["description"] != nil {
		t.Errorf("another server changed: %v", v)
	}
}

func TestDeleteServer(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	kept := e.createServer(owner, "Kalan")
	e.clk.Advance(time.Second)
	id := e.createServer(owner, "Silinecek")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)

	// Fill every table that hangs off a server.
	svc := e.service(id, "minecraft", "running")
	alert := e.alert(id, "open")
	e.exec(`UPDATE alerts SET rule_id = (SELECT id FROM alert_rules WHERE server_id = $1 AND metric = 'cpu') WHERE id = $2`, id, alert)
	e.exec(`INSERT INTO notifications (user_id, alert_id, title, body) VALUES ($1, $2, 't', 'b')`, owner.userID, alert)
	e.exec(`INSERT INTO service_permissions (server_member_id, service_id, can_start) SELECT id, $2, true FROM server_members WHERE server_id = $1 AND user_id = $3`, id, svc, operator.userID)
	e.exec(`INSERT INTO service_events (service_id, to_status, occurred_at) VALUES ($1, 'running', now())`, svc)
	e.exec(`INSERT INTO agents (server_id, token_hash, pairing_secret_hash, pairing_expires_at) VALUES ($1, 'h', 'x', now())`, id)
	e.exec(`INSERT INTO server_status_events (server_id, status, occurred_at) VALUES ($1, 'online', now())`, id)
	e.exec(`INSERT INTO metric_samples (server_id, ts, cpu_pct, mem_pct, disk_pct, net_rx_bps, net_tx_bps) VALUES ($1, now(), 1, 1, 1, 1, 1)`, id)
	e.exec(`INSERT INTO metric_rollups (server_id, bucket_start, sample_count, cpu_avg, cpu_max, mem_avg, mem_max, disk_max) VALUES ($1, now(), 1, 1, 1, 1, 1, 1)`, id)
	e.exec(`INSERT INTO invite_links (server_id, role_id, code_hash, expires_at, max_uses, created_by) SELECT $1, id, 'h', now(), 1, $2 FROM roles WHERE name = 'viewer'`, id, owner.userID)
	e.exec(`INSERT INTO notification_preferences (user_id, server_id) VALUES ($1, $2), ($1, NULL)`, owner.userID, id)
	e.exec(`WITH c AS (INSERT INTO commands (server_id, service_id, requested_by, action, idempotency_key, expires_at)
			VALUES ($1, $2, $3, 'start', gen_random_uuid(), now()) RETURNING id)
		INSERT INTO command_results (command_id, success, finished_at) SELECT id, true, now() FROM c`, id, svc, operator.userID)

	e.clk.Advance(time.Second)
	path := "/api/v1/servers/" + id
	if r := e.doFrom("192.0.2.7", "DELETE", path, owner.access, nil).want(204); len(r.body) != 0 {
		t.Errorf("body = %s", r.body)
	}
	for _, method := range []string{"GET", "PATCH", "DELETE"} {
		e.do(method, path, owner.access, obj{}).wantError(404, "not_found")
	}

	for _, table := range []string{"agents", "services", "service_events", "service_permissions", "server_status_events", "metric_samples",
		"metric_rollups", "alerts", "invite_links", "commands", "command_results"} {
		if n := e.count(`SELECT count(*) FROM ` + table); n != 0 {
			t.Errorf("%s keeps %d rows", table, n)
		}
	}
	// The other server and the user's own rows stay.
	if n := e.count(`SELECT count(*) FROM alert_rules WHERE server_id = $1`, kept); n != 6 {
		t.Errorf("the other server has %d rules", n)
	}
	if e.count(`SELECT count(*) FROM alert_rules`) != 6 || e.count(`SELECT count(*) FROM server_members`) != 1 ||
		e.count(`SELECT count(*) FROM notifications WHERE alert_id IS NULL`) != 1 || e.count(`SELECT count(*) FROM notification_preferences`) != 1 {
		t.Error("wrong rows were deleted")
	}

	// Its history survives without a server, still naming it.
	want := []auditRow{
		{Actor: &owner.userID, Target: &id, Action: "server.created", Result: "success", Type: "server",
			Metadata: obj{"name": "Silinecek"}, CreatedAt: e.clk.Now().Add(-time.Second)},
		{Actor: &owner.userID, Target: &id, Action: "server.deleted", Result: "success", Type: "server",
			IP: "192.0.2.7", Metadata: obj{"name": "Silinecek"}, CreatedAt: e.clk.Now()},
	}
	rows := e.auditRows("server_id IS NULL")
	if len(rows) == 2 {
		rows[0].IP = "" // the helper created it from an arbitrary address
	}
	if !reflect.DeepEqual(rows, want) {
		t.Errorf("audit = %+v", rows)
	}
}

// Work that cannot be recorded must not happen.
func TestServerChangesRollBackWithoutAudit(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	path := "/api/v1/servers/" + e.createServer(owner, "Ev")
	e.exec(`ALTER TABLE audit_logs ADD CONSTRAINT block_writes CHECK (false) NOT VALID`)

	e.do("POST", "/api/v1/servers", owner.access, obj{"name": "Yeni"}).wantError(500, "internal")
	e.do("PATCH", path, owner.access, obj{"name": "Yeni"}).wantError(500, "internal")
	e.do("DELETE", path, owner.access, nil).wantError(500, "internal")
	if e.count(`SELECT count(*) FROM servers WHERE name = 'Ev'`) != 1 || e.count(`SELECT count(*) FROM servers`) != 1 ||
		e.count(`SELECT count(*) FROM server_members`) != 1 || e.count(`SELECT count(*) FROM alert_rules`) != 6 {
		t.Error("unrecorded work was committed")
	}
}
