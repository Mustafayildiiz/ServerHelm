package handler_test

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"regexp"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
)

// auditRule is what a route that changes something leaves in the audit log: one record
// with the action, or nothing for a reason.
type auditRule struct {
	action  string
	nothing string
	// reads is set when the route changes no data, although it is not a GET.
	reads bool
}

// expectedAudit lists every route that changes something. A new one must be added here on
// purpose. docs/moduller/denetim-kaydi.md says which actions there are.
var expectedAudit = map[string]auditRule{
	"POST /api/v1/auth/register":            {nothing: "the account has no server yet"},
	"POST /api/v1/auth/login":               {nothing: "signing in changes nothing on a server"},
	"POST /api/v1/auth/refresh":             {nothing: "part of a session"},
	"POST /api/v1/auth/logout":              {nothing: "part of a session"},
	"POST /api/v1/auth/forgot-password":     {nothing: "anybody can ask for a link; only its use is recorded"},
	"POST /api/v1/auth/reset-password":      {action: "account.password_reset"},
	"POST /api/v1/auth/verify-email":        {nothing: "the account has no server yet"},
	"POST /api/v1/auth/resend-verification": {nothing: "the account has no server yet"},
	"PATCH /api/v1/me":                      {nothing: "the profile belongs to no server"},
	"PATCH /api/v1/me/email":                {nothing: "only possible before the account has a server"},
	"POST /api/v1/me/password":              {action: "account.password_changed"},
	"POST /api/v1/me/delete":                {action: "account.deleted"},

	"POST /api/v1/servers":                   {action: "server.created"},
	"PATCH /api/v1/servers/{id}":             {action: "server.updated"},
	"DELETE /api/v1/servers/{id}":            {action: "server.deleted"},
	"POST /api/v1/servers/{id}/pair":         {action: "agent.paired"},
	"POST /api/v1/servers/{id}/agent/revoke": {action: "agent.revoked"},

	"PATCH /api/v1/servers/{id}/members/{user_id}":                   {action: "member.role_changed"},
	"DELETE /api/v1/servers/{id}/members/{user_id}":                  {action: "member.removed"},
	"PUT /api/v1/servers/{id}/members/{user_id}/service-permissions": {action: "member.permissions_changed"},
	"PUT /api/v1/servers/{id}/members/{user_id}/permissions":         {action: "member.permissions_changed"},
	"POST /api/v1/servers/{id}/invites":                              {action: "invite.created"},
	"DELETE /api/v1/servers/{id}/invites/{invite_id}":                {action: "invite.revoked"},
	"POST /api/v1/invites/preview":                                   {nothing: "only shows the invite; the code is in the body to keep it out of logs", reads: true},
	"POST /api/v1/invites/accept":                                    {action: "member.joined"},

	"POST /api/v1/services/{service_id}/commands": {action: "command.created"},
	"POST /api/v1/services/{service_id}/logs":     {action: "command.created"},

	"POST /api/v1/servers/{id}/alert-rules":  {action: "alert_rule.created"},
	"PATCH /api/v1/alert-rules/{rule_id}":    {action: "alert_rule.updated"},
	"DELETE /api/v1/alert-rules/{rule_id}":   {action: "alert_rule.deleted"},
	"POST /api/v1/alerts/{alert_id}/ack":     {action: "alert.acknowledged"},
	"POST /api/v1/alerts/{alert_id}/resolve": {action: "alert.resolved"},

	"POST /api/v1/notifications/{notification_id}/read":              {nothing: "concerns only the user"},
	"POST /api/v1/notifications/read-all":                            {nothing: "concerns only the user"},
	"PUT /api/v1/me/notification-preferences":                        {nothing: "concerns only the user"},
	"PUT /api/v1/me/notification-preferences/servers/{server_id}":    {nothing: "concerns only the user"},
	"DELETE /api/v1/me/notification-preferences/servers/{server_id}": {nothing: "concerns only the user"},
	"POST /api/v1/devices":                                           {nothing: "concerns only the user"},

	"POST /agent/v1/pair/start":                   {nothing: "no server yet; the owner's half is recorded as agent.paired"},
	"GET /agent/v1/pair/status":                   {nothing: "hands over the key of a pairing that is recorded already"},
	"POST /agent/v1/heartbeat":                    {nothing: "report of an agent, not an action of a user"},
	"POST /agent/v1/metrics":                      {nothing: "report of an agent, not an action of a user"},
	"PUT /agent/v1/services":                      {nothing: "report of an agent, not an action of a user"},
	"GET /agent/v1/commands/poll":                 {nothing: "a step of a command that is recorded already"},
	"POST /agent/v1/commands/{command_id}/ack":    {nothing: "a step of a command that is recorded already"},
	"POST /agent/v1/commands/{command_id}/result": {action: "command.finished"},

	"POST /api/v1/servers/{id}/terminal": {action: "terminal.opened", reads: true}, // sessions are in memory
	"POST /agent/v1/terminal/enable":     {action: "terminal.enabled"},
	"POST /agent/v1/terminal/disable":    {action: "terminal.disabled"},
	"GET /agent/v1/terminal/poll":        {nothing: "a sign of life of the program"},
}

// undecided returns the routes for which nobody has decided what they record. A GET that
// changes something shows only when it is called.
func undecided(routes []handler.Route) []string {
	var keys []string
	for _, rt := range routes {
		key := rt.Method + " " + rt.Path
		if _, ok := expectedAudit[key]; !ok && rt.Method != http.MethodGet {
			keys = append(keys, key)
		}
	}
	return keys
}

// contents is a hash of everything in the database but the audit log.
func (e *env) contents() string {
	e.t.Helper()
	var tables []string
	e.query(&tables, `SELECT array_agg(tablename::text) FROM pg_tables WHERE schemaname = current_schema() AND tablename <> 'audit_logs'`)
	var parts []string
	for _, table := range tables {
		parts = append(parts, `(SELECT string_agg(t::text, ' ' ORDER BY t::text) FROM `+table+` t)`)
	}
	var hash string
	e.query(&hash, `SELECT md5(concat_ws('|', `+strings.Join(parts, ", ")+`))`)
	return hash
}

// secretKeys are the fields of requests and answers that must never get into a record.
var secretKeys = []string{"password", "current_password", "new_password", "access_token", "refresh_token", "token", "code", "url",
	"pairing_secret", "agent_token", "terminal_token", "fcm_token", "output"}

// collectSecrets returns the secrets of all requests and answers from now on, by field.
func (e *env) collectSecrets() map[string][]string {
	secrets := map[string][]string{}
	collect := func(raw []byte) {
		var fields obj
		if json.Unmarshal(raw, &fields) != nil {
			return
		}
		for _, key := range secretKeys {
			if value, ok := fields[key].(string); ok {
				secrets[key] = append(secrets[key], value, strings.ReplaceAll(value, "-", ""))
			}
		}
	}
	next := e.server
	e.server = http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		sent, _ := io.ReadAll(r.Body)
		r.Body = io.NopCloser(bytes.NewReader(sent))
		rec := httptest.NewRecorder()
		next.ServeHTTP(rec, r)
		collect(sent)
		collect(rec.Body.Bytes())
		for key, values := range rec.Header() {
			w.Header()[key] = values
		}
		w.WriteHeader(rec.Code)
		_, _ = w.Write(rec.Body.Bytes())
	})
	return secrets
}

// auditDoc is a row of the table in docs/moduller/denetim-kaydi.md.
type auditDoc struct {
	results, target string
	keys            []string // of the metadata, sorted
}

var (
	quotedCode    = regexp.MustCompile("`([a-z_]+\\.[a-z_]+)`")
	quotedWord    = regexp.MustCompile("`([a-z_]+)`")
	inParentheses = regexp.MustCompile(`\([^)]*\)`)
	anyUUID       = regexp.MustCompile(`[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}`)
)

// documentedAudit returns the rows by action.
func documentedAudit(t *testing.T) map[string]auditDoc {
	t.Helper()
	raw, err := os.ReadFile("../../../docs/moduller/denetim-kaydi.md")
	if err != nil {
		t.Fatal(err)
	}
	docs := map[string]auditDoc{}
	for line := range strings.Lines(string(raw)) {
		cells := strings.Split(strings.TrimSpace(line), "|")
		codes := quotedCode.FindAllStringSubmatch(line, -1)
		if len(cells) != 6 || len(codes) == 0 {
			continue
		}
		doc := auditDoc{results: strings.TrimSpace(cells[2])}
		if target := quotedWord.FindStringSubmatch(cells[3]); target != nil {
			doc.target = target[1]
		}
		for _, key := range quotedWord.FindAllStringSubmatch(inParentheses.ReplaceAllString(cells[4], ""), -1) {
			doc.keys = append(doc.keys, key[1])
		}
		slices.Sort(doc.keys)
		for _, code := range codes {
			docs[code[1]] = doc
		}
	}
	if len(docs) == 0 {
		t.Fatal("no table of actions in the document")
	}
	return docs
}

// TestEveryChangeIsAudited calls every route. One that changes something must leave the
// record in expectedAudit, and one without a rule must not change anything.
func TestEveryChangeIsAudited(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	routes := slices.Concat(e.api.Routes(), e.api.AgentRoutes())
	if keys := undecided(routes); len(keys) != 0 {
		t.Errorf("decide in expectedAudit what these routes record: %v", keys)
	}
	if keys := undecided([]handler.Route{{Method: "POST", Path: "/api/v1/new"}}); len(keys) != 1 {
		t.Error("a new route is not noticed")
	}

	secrets := e.collectSecrets()
	owner, guest := e.registerVerified("owner@serverhelm.test"), e.registerVerified("guest@serverhelm.test")
	newcomer := e.register("new@serverhelm.test")
	newcomerCode := e.mailedCode("new@serverhelm.test")

	type request struct {
		path, bearer string
		body         any
	}
	// unverified registers an account that may ask for a new code already.
	unverified := func(email string) session {
		s := e.register(email)
		e.clk.Advance(time.Minute)
		return s
	}
	// agentOf pairs an agent with the server and gives it a service.
	agentOf := func(server string) (key, service string) {
		key = e.pairedAgent(owner, server)
		e.heartbeat(key).want(200)
		e.sync(key, reported("minecraft", "running")).want(204)
		return key, e.serviceID(server, "minecraft")
	}
	// The requests that need more than a server and the body in expectedAccess.
	requests := map[string]func(server string) request{
		"POST /api/v1/auth/register": func(string) request {
			return request{body: obj{"display_name": "Elif", "email": "elif@serverhelm.test", "password": testPassword}}
		},
		"POST /api/v1/auth/login": func(string) request {
			return request{body: obj{"email": "owner@serverhelm.test", "password": testPassword}}
		},
		"POST /api/v1/auth/refresh": func(string) request {
			return request{body: obj{"refresh_token": e.login("owner@serverhelm.test", testPassword).session(200).refresh}}
		},
		"POST /api/v1/auth/logout": func(string) request {
			return request{body: obj{"refresh_token": e.login("owner@serverhelm.test", testPassword).session(200).refresh}}
		},
		"POST /api/v1/auth/forgot-password": func(string) request {
			return request{body: obj{"email": "guest@serverhelm.test"}}
		},
		"POST /api/v1/auth/reset-password": func(string) request {
			e.registerVerified("forgetful@serverhelm.test")
			e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": "forgetful@serverhelm.test"}).want(202)
			return request{body: obj{"token": e.mailedResetToken("forgetful@serverhelm.test"), "password": "another long password"}}
		},
		"POST /api/v1/auth/verify-email": func(string) request {
			return request{bearer: newcomer.access, body: obj{"code": newcomerCode}}
		},
		"POST /api/v1/auth/resend-verification": func(string) request {
			return request{bearer: unverified("late@serverhelm.test").access}
		},
		"PATCH /api/v1/me": func(string) request { return request{body: obj{"display_name": "Mert"}} },
		"PATCH /api/v1/me/email": func(string) request {
			return request{bearer: unverified("wrong@serverhelm.test").access, body: obj{"email": "right@serverhelm.test"}}
		},
		"POST /api/v1/me/password": func(string) request {
			s := e.registerVerified("careful@serverhelm.test")
			return request{bearer: s.access, body: obj{"current_password": testPassword, "new_password": "another long password"}}
		},
		"POST /api/v1/me/delete": func(string) request {
			s := e.registerVerified("leaving@serverhelm.test")
			return request{bearer: s.access, body: obj{"password": testPassword}}
		},
		"POST /api/v1/servers": func(string) request { return request{body: obj{"name": "Yazlık"}} },
		"POST /api/v1/servers/{id}/agent/revoke": func(server string) request {
			agentOf(server)
			return request{}
		},
		"PUT /api/v1/servers/{id}/members/{user_id}/service-permissions": func(server string) request {
			return request{body: obj{"items": list(grant(e.service(server, "minecraft", "running"), "can_start"))}}
		},
		"PUT /api/v1/servers/{id}/members/{user_id}/permissions": func(string) request {
			return request{body: obj{"role": "operator", "grants": list(obj{"code": "report.view", "scope": "all"})}}
		},
		"POST /api/v1/invites/preview": func(server string) request {
			return request{bearer: guest.access, body: obj{"code": e.createInvite(owner, server, "viewer", 1).code}}
		},
		"POST /api/v1/invites/accept": func(server string) request {
			return request{bearer: guest.access, body: obj{"code": e.createInvite(owner, server, "viewer", 1).code}}
		},
		"POST /api/v1/notifications/{notification_id}/read": func(string) request {
			return request{path: "/api/v1/notifications/" + e.notification(owner.userID, "", "CPU %92") + "/read"}
		},
		"POST /api/v1/notifications/read-all": func(string) request {
			e.notification(owner.userID, "", "CPU %92")
			return request{}
		},
		"PUT /api/v1/me/notification-preferences": func(string) request { return request{body: preference()} },
		"DELETE /api/v1/me/notification-preferences/servers/{server_id}": func(server string) request {
			e.do("PUT", preferencePath+"/servers/"+server, owner.access, preference()).want(200)
			return request{}
		},
		"POST /api/v1/devices": func(string) request {
			return request{body: obj{"fcm_token": "test-device-token", "platform": "android"}}
		},

		"POST /agent/v1/pair/start": func(string) request { return request{body: obj{"version": "0.1.0", "os_info": "Ubuntu 24.04"}} },
		"GET /agent/v1/pair/status": func(server string) request {
			p := e.startPairing()
			e.pair(owner, server, p.code).want(200)
			return request{bearer: p.secret}
		},
		"POST /agent/v1/heartbeat": func(server string) request {
			return request{bearer: e.pairedAgent(owner, server), body: obj{"version": "0.2.0", "os_info": "Ubuntu 24.04", "booted_at": "2026-01-19T12:00:00Z"}}
		},
		"POST /agent/v1/metrics": func(server string) request {
			key, _ := agentOf(server)
			return request{bearer: key, body: obj{"samples": list(sample(e.clk.Now(), 20))}}
		},
		"PUT /agent/v1/services": func(server string) request {
			key, _ := agentOf(server)
			return request{bearer: key, body: obj{"services": list(reported("minecraft", "stopped"))}}
		},
		"GET /agent/v1/commands/poll": func(server string) request {
			key, service := agentOf(server)
			e.command(owner, service, "stop").want(202)
			return request{bearer: key}
		},
		"POST /agent/v1/commands/{command_id}/ack": func(server string) request {
			key, service := agentOf(server)
			e.command(owner, service, "stop").want(202)
			return request{path: "/agent/v1/commands/" + e.fetch(key)[0] + "/ack", bearer: key}
		},
		"POST /agent/v1/commands/{command_id}/result": func(server string) request {
			key, service := agentOf(server)
			e.command(owner, service, "logs_tail").want(202)
			command := e.fetch(key)[0]
			e.ack(key, command).want(204)
			return request{path: "/agent/v1/commands/" + command + "/result", bearer: key, body: obj{"outcome": "succeeded", "output": "[Server] Done"}}
		},
	}

	requests["POST /api/v1/servers/{id}/terminal"] = func(server string) request {
		e.terminalReady(server)
		return request{body: obj{"password": testPassword}}
	}
	requests["POST /agent/v1/terminal/enable"] = func(server string) request { return request{bearer: e.storedAgent(server)} }
	requests["POST /agent/v1/terminal/disable"] = func(server string) request {
		key, _ := e.terminalReady(server)
		return request{bearer: key}
	}
	requests["GET /agent/v1/terminal/poll"] = func(server string) request {
		_, key := e.terminalReady(server)
		e.openTerminal(owner, server) // so that the poll does not wait
		e.exec(`UPDATE agents SET terminal_last_seen_at = NULL`)
		return request{bearer: key}
	}

	var records []auditRow
	for _, rt := range routes {
		if isStream(rt) { // TestTerminalStream
			continue
		}
		key := rt.Method + " " + rt.Path
		server := e.createServer(owner, "Ev")
		var req request
		if prepare := requests[key]; prepare != nil {
			req = prepare(server)
		} else if access := expectedAccess[key]; access.prepare != nil {
			req.body = access.prepare(e)
		} else {
			req.body = access.body
		}
		if req.path == "" {
			req.path = e.routePath(rt, server)
		}
		if req.bearer == "" {
			req.bearer = owner.access
		}
		e.runBackground()
		e.exec(`DELETE FROM audit_logs`)
		before := e.contents()

		if r := e.do(rt.Method, req.path, req.bearer, req.body); r.status >= 300 {
			t.Errorf("%s = %d %s", key, r.status, r.body)
			continue
		}
		e.runBackground()
		changed := e.contents() != before
		written := e.auditRows("true")
		var actions []string
		for _, record := range written {
			actions = append(actions, record.Action)
		}
		records = append(records, written...)

		rule, ok := expectedAudit[key]
		switch {
		case !ok && changed:
			t.Errorf("%s changes data; decide in expectedAudit what it records", key)
		case ok && (rule.action == "") == (rule.nothing == ""):
			t.Errorf("%s needs either an action or a reason", key)
		case ok && changed == rule.reads:
			t.Errorf("%s changes data = %v, so this call proves nothing", key, changed)
		case rule.action == "" && len(actions) != 0, rule.action != "" && !slices.Equal(actions, []string{rule.action}):
			t.Errorf("%s records %q, want %q", key, actions, rule.action)
		}
	}
	for key := range expectedAudit {
		if !slices.ContainsFunc(routes, func(rt handler.Route) bool { return rt.Method+" "+rt.Path == key }) {
			t.Errorf("%s is not a route", key)
		}
	}

	// A denied command is recorded too, and the servers of a deleted account.
	server := e.createServer(owner, "Ev")
	e.addMember(server, guest, "viewer")
	member := e.registerVerified("member@serverhelm.test")
	e.addMember(server, member, "viewer")
	e.exec(`DELETE FROM audit_logs`)
	e.do("POST", "/api/v1/me/delete", member.access, obj{"password": testPassword}).want(204)
	e.command(guest, e.service(server, "minecraft", "running"), "stop").wantError(403, "forbidden")
	e.do("POST", "/api/v1/servers/"+server+"/terminal", guest.access, obj{"password": testPassword}).wantError(403, "forbidden")
	e.terminals.Close() // ends the terminals from above
	records = append(records, e.auditRows("true")...)

	// Every record looks as the document says, and every documented one was written.
	docs := documentedAudit(t)
	seen := map[string]bool{}
	for _, record := range records {
		seen[record.Action] = true
		doc := docs[record.Action]
		if found := keys(record.Metadata); !strings.Contains(doc.results, record.Result) || record.Type != doc.target || !slices.Equal(found, doc.keys) {
			t.Errorf("%s: %s, target %q, metadata %v; the document says %+v", record.Action, record.Result, record.Type, found, doc)
		}
		metadata, err := json.Marshal(record.Metadata)
		if err != nil {
			t.Fatal(err)
		}
		// Six digits of a mailed code may also be part of an id.
		text := anyUUID.ReplaceAllString(string(metadata), "")
		for field, values := range secrets {
			for _, secret := range values {
				if strings.Contains(text, secret) {
					t.Errorf("%s: the metadata %s contain the %s %q", record.Action, metadata, field, secret)
				}
			}
		}
	}
	retired := []string{"service_permission.updated"} // only in records from before B-12
	for action := range docs {
		if !seen[action] && !slices.Contains(retired, action) {
			t.Errorf("no route has recorded %s", action)
		}
	}
	for _, field := range secretKeys {
		if len(secrets[field]) == 0 {
			t.Errorf("no request had a %s, so nothing proves that it stays out of the records", field)
		}
	}
}
