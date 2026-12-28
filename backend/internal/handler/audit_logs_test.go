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

// storedAudit adds an audit record without the API. An empty actor stands for the system.
func (e *env) storedAudit(serverID, actorID, action, result string, metadata obj, at time.Time) {
	e.t.Helper()
	raw, err := json.Marshal(metadata)
	if err != nil {
		e.t.Fatal(err)
	}
	e.exec(`INSERT INTO audit_logs (server_id, actor_user_id, action, result, ip, metadata, created_at)
		VALUES ($1, nullif($2, '')::uuid, $3, $4, '192.0.2.1', $5, $6)`, serverID, actorID, action, result, raw, at)
}

func (e *env) auditLogs(by session, serverID string, query url.Values) response {
	e.t.Helper()
	return e.do("GET", "/api/v1/servers/"+serverID+"/audit-logs?"+query.Encode(), by.access, nil)
}

// auditPage returns the actions on a page and the cursor of the next one.
func (r response) auditPage() (actions []any, next string) {
	r.t.Helper()
	v := r.want(200).json()
	actions = list()
	for _, item := range v["items"].([]any) {
		actions = append(actions, item.(obj)["action"])
	}
	next, _ = v["next_cursor"].(string)
	return actions, next
}

func TestAuditLogFields(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)
	jellyfin := e.service(id, "jellyfin", "running")
	e.exec(`DELETE FROM audit_logs`)

	e.doFrom("192.0.2.9", "POST", commandPath(jellyfin, "stop"), operator.access, commandBody("stop", uuid.NewString())).wantError(403, "forbidden")
	e.storedAudit(id, "", "future.action", "failed", obj{}, e.clk.Now().Add(-time.Minute))
	r := e.auditLogs(owner, id, nil).want(200)
	v := r.json()
	items := v["items"].([]any)
	for _, item := range items {
		if _, err := uuid.Parse(item.(obj)["id"].(string)); err != nil {
			t.Error(err)
		}
		delete(item.(obj), "id")
	}
	want := obj{
		"items": list(
			obj{
				"actor": obj{"id": operator.userID, "display_name": "Ahmet"}, "action": "command.denied", "result": "denied",
				"target_type": "service", "target_id": jellyfin, "metadata": obj{"service_name": "jellyfin", "action": "stop"},
				"created_at": "2026-01-31T12:00:00Z",
			},
			obj{
				"actor": nil, "action": "future.action", "result": "failed", "target_type": nil, "target_id": nil, "metadata": obj{},
				"created_at": "2026-01-31T11:59:00Z",
			}),
		"next_cursor": nil,
	}
	if !reflect.DeepEqual(v, want) {
		t.Errorf("audit logs =\n%v, want\n%v", v, want)
	}
	if e.count(`SELECT count(*) FROM audit_logs WHERE ip IS NOT NULL`) != 2 {
		t.Fatal("the test needs records with an address")
	}
	if strings.Contains(string(r.body), "192.0.2.") {
		t.Errorf("the answer holds an address: %s", r.body)
	}
}

func TestAuditLogFilters(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	guest := e.registerVerified("b@serverhelm.test")
	e.do("PATCH", "/api/v1/me", guest.access, obj{"display_name": "Zeynep Aras"}).want(200)
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	e.exec(`DELETE FROM audit_logs`)
	now := e.clk.Now()
	ago := func(hours int) time.Time { return now.Add(-time.Duration(hours) * time.Hour) }
	e.storedAudit(id, guest.userID, "command.created", "success", obj{"service_name": "minecraft", "action": "start"}, ago(5))
	e.storedAudit(id, guest.userID, "command.finished", "failed", obj{"service_name": "minecraft", "action": "start", "status": "timeout"}, ago(4))
	e.storedAudit(id, guest.userID, "command.denied", "denied", obj{"service_name": "jellyfin", "action": "stop"}, ago(3))
	e.storedAudit(id, owner.userID, "command.denied", "denied", obj{"service_name": "minecraft", "action": "stop"}, ago(2))
	e.storedAudit(id, "", "agent.revoked", "success", obj{"name": "Ev"}, ago(1))
	e.storedAudit(other, owner.userID, "server.updated", "success", obj{"name": "Diğer"}, ago(1))
	e.exec(`INSERT INTO audit_logs (actor_user_id, action, result) VALUES ($1, 'account.password_changed', 'success')`, owner.userID)

	created, finished, denied, revoked := "command.created", "command.finished", "command.denied", "agent.revoked"
	at := func(hours int) string { return ago(hours).Format(time.RFC3339) }
	for _, c := range []struct {
		query url.Values
		want  []any
	}{
		{nil, list(revoked, denied, denied, finished, created)},
		{url.Values{"result": {"success"}}, list(revoked, created)},
		{url.Values{"result": {"denied"}}, list(denied, denied)},
		{url.Values{"result": {"failed"}}, list(finished)},
		{url.Values{"action": {denied}}, list(denied, denied)},
		{url.Values{"action": {"command"}}, list()}, // the whole code, not a part of it
		{url.Values{"user_id": {guest.userID}}, list(denied, finished, created)},
		{url.Values{"user_id": {uuid.NewString()}}, list()},
		{url.Values{"from": {at(3)}}, list(revoked, denied, denied)},
		{url.Values{"to": {at(3)}}, list(finished, created)},
		{url.Values{"from": {"2026-01-31T14:00:00+03:00"}}, list(revoked)},
		{url.Values{"from": {at(1)}, "to": {at(3)}}, list()},
		{url.Values{"q": {"minecraft"}}, list(denied, finished, created)},
		{url.Values{"q": {"minecraft"}, "result": {"denied"}}, list(denied)},
		{url.Values{"q": {"zeynep"}, "action": {denied}}, list(denied)},
		{url.Values{"q": {"zeynep"}, "user_id": {owner.userID}}, list()},
		{url.Values{"user_id": {guest.userID}, "from": {at(4)}, "to": {at(3)}}, list(finished)},
		{url.Values{"q": {"craft"}, "result": {"success"}, "action": {created}, "user_id": {guest.userID}, "from": {at(5)}, "to": {at(4)}}, list(created)},
		{url.Values{"q": {""}, "result": {""}, "action": {""}, "user_id": {""}, "from": {""}, "to": {""}}, list(revoked, denied, denied, finished, created)},
	} {
		if got, next := e.auditLogs(owner, id, c.query).auditPage(); !reflect.DeepEqual(got, c.want) || next != "" {
			t.Errorf("%v = %v (next %q), want %v", c.query, got, next, c.want)
		}
	}
	if got, _ := e.auditLogs(owner, other, nil).auditPage(); !reflect.DeepEqual(got, list("server.updated")) {
		t.Errorf("the other server = %v", got)
	}

	path := "/api/v1/servers/" + id + "/audit-logs?"
	for _, query := range []string{"result=ok", "result=success,denied", "user_id=nope", "from=yesterday", "to=2026-01-31", "limit=0", "cursor=nope",
		"q=%00", "q=%ff", "action=%00", "action=%ff"} {
		e.do("GET", path+query, owner.access, nil).wantError(400, "bad_request")
	}
	e.do("GET", "/api/v1/servers/nope/audit-logs", owner.access, nil).wantError(400, "bad_request")
}

func TestAuditLogSearch(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	guest := e.registerVerified("b@serverhelm.test")
	e.do("PATCH", "/api/v1/me", guest.access, obj{"display_name": "Işıl İnce"}).want(200)
	id := e.createServer(owner, "Ev")
	e.exec(`DELETE FROM audit_logs`)
	now := e.clk.Now()
	// The action codes only tell the records apart.
	for i, record := range []struct {
		code, actor string
		metadata    obj
	}{
		{"by guest", guest.userID, obj{}},
		{"server", "", obj{"name": "IŞIK Sunucusu"}},
		{"service", "", obj{"service_name": "yedek_%50\\a", "action": "logs_tail", "status": "rejected"}},
		{"member", "", obj{"member_name": "Şükrü Çağlar", "old_role": "viewer", "new_role": "operator"}},
		{"alert", "", obj{"title": "CPU %92"}},
		{"changes", "", obj{"changes": obj{"name": obj{"old": "eskiad", "new": "yeniad"}}}},
	} {
		e.storedAudit(id, record.actor, record.code, "success", record.metadata, now.Add(-time.Duration(i)*time.Second))
	}
	for q, want := range map[string][]any{
		"ışıl":           list("by guest"),
		"IŞIL İNCE":      list("by guest"),
		"işil":           list("by guest"),
		"ince":           list("by guest"),
		"ışık":           list("server"),
		"sunucusu":       list("server"),
		" SUNUCUSU ":     list("server"),
		"ışı":            list("by guest", "server"),
		"YEDEK":          list("service"),
		"şükrü çağlar":   list("member"),
		"ÇAĞLAR":         list("member"),
		"cpu":            list("alert"),
		"%":              list("service", "alert"), // no wildcards
		"_":              list("service"),
		"\\":             list("service"),
		"%92":            list("alert"),
		"y%50":           list(),
		"ahmet":          list(), // the owner did nothing here
		"server":         list(), // neither codes nor other metadata
		"logs_tail":      list(),
		"rejected":       list(),
		"viewer":         list(),
		"eskiad":         list(),
		"sunucusu yedek": list(), // each name on its own
		"ince server":    list(),
	} {
		if got, _ := e.auditLogs(owner, id, url.Values{"q": {q}}).auditPage(); !reflect.DeepEqual(got, want) {
			t.Errorf("q=%q = %v, want %v", q, got, want)
		}
	}
}

func TestAuditLogPages(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.exec(`DELETE FROM audit_logs`)
	for i := range 7 {
		// Two moments, so that a page ends between equal times and between different ones.
		at := e.clk.Now().Add(-time.Duration(i%2) * time.Hour)
		e.storedAudit(id, owner.userID, "command.denied", "denied", obj{"service_name": "minecraft"}, at)
		e.storedAudit(id, owner.userID, "command.created", "success", obj{"service_name": "minecraft"}, at)
	}
	for _, filter := range []url.Values{{}, {"result": {"denied"}}, {"q": {"mine"}, "result": {"denied"}}} {
		rows := e.count(`SELECT count(*) FROM audit_logs`)
		if filter.Has("result") {
			rows /= 2
		}
		for _, limit := range []string{"1", "2", "3", "7", "100"} {
			var ids []string
			query := url.Values{"limit": {limit}}
			for key, value := range filter {
				query[key] = value
			}
			for range rows {
				v := e.auditLogs(owner, id, query).want(200).json()
				for _, item := range v["items"].([]any) {
					ids = append(ids, item.(obj)["id"].(string))
				}
				next, more := v["next_cursor"].(string)
				if !more {
					break
				}
				query.Set("cursor", next)
			}
			// All rows in one order, so none is missing and none is there twice.
			var want []string
			e.query(&want, `SELECT array_agg(id::text ORDER BY created_at DESC, id DESC) FROM audit_logs WHERE $1 = '' OR result = $1`, filter.Get("result"))
			if len(want) != rows || !reflect.DeepEqual(ids, want) {
				t.Errorf("%v in pages of %s = %v, want %v", filter, limit, ids, want)
			}
		}
	}
	// A full last page has no next one.
	if v := e.auditLogs(owner, id, url.Values{"limit": {"14"}}).want(200).json(); len(v["items"].([]any)) != 14 || v["next_cursor"] != nil {
		t.Errorf("last page = %v", v)
	}
}

// Records outlive what they are about.
func TestAuditLogKeepsHistory(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	e.do("PATCH", "/api/v1/me", admin.access, obj{"display_name": "Elif Kaya"}).want(200)
	id := e.createServer(owner, "Ev")
	e.addMember(id, admin, "admin")
	e.exec(`DELETE FROM audit_logs`)

	rule := e.ruleID(id, "cpu")
	e.do("DELETE", "/api/v1/alert-rules/"+rule, admin.access, nil).want(204)
	e.clk.Advance(time.Second)
	if got, _ := e.auditLogs(admin, id, nil).auditPage(); !reflect.DeepEqual(got, list("alert_rule.deleted")) {
		t.Errorf("records for an admin = %v", got)
	}
	e.do("DELETE", memberPath(id, admin.userID), owner.access, nil).want(204)
	e.exec(`UPDATE users SET status = 'disabled' WHERE id = $1`, admin.userID)
	if _, err := e.pool.Exec(context.Background(), `DELETE FROM users WHERE id = $1`, admin.userID); err == nil {
		t.Fatal("a user with records was deleted, so nobody knows any more who it was")
	}
	e.do("PATCH", "/api/v1/servers/"+id, owner.access, obj{"name": "Yazlık"}).want(200)

	// Neither the rule nor the member is there any more.
	items := e.auditLogs(owner, id, url.Values{"user_id": {admin.userID}}).want(200).json()["items"].([]any)
	if len(items) != 1 {
		t.Fatalf("records of a removed member = %v", items)
	}
	record := items[0].(obj)
	if want := (obj{"id": admin.userID, "display_name": "Elif Kaya"}); record["target_id"] != rule || !reflect.DeepEqual(record["actor"], want) {
		t.Errorf("record = %v, want target %s and actor %v", record, rule, want)
	}
	if got, _ := e.auditLogs(owner, id, url.Values{"q": {"elif"}}).auditPage(); !reflect.DeepEqual(got, list("member.removed", "alert_rule.deleted")) {
		t.Errorf("records that name a removed member = %v", got)
	}

	// The records of a deleted server stay in the database, but belong to no list.
	other := e.createServer(owner, "Diğer")
	e.do("DELETE", "/api/v1/servers/"+id, owner.access, nil).want(204)
	e.auditLogs(owner, id, nil).wantError(404, "not_found")
	if got, _ := e.auditLogs(owner, other, nil).auditPage(); !reflect.DeepEqual(got, list("server.created")) {
		t.Errorf("records of another server = %v", got)
	}
}
