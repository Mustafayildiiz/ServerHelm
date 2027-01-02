package handler_test

import (
	"context"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

func isStream(rt handler.Route) bool { return strings.HasSuffix(rt.Path, "/stream") }

// storedAgent gives a server a paired agent without the limits of pairing.
func (e *env) storedAgent(server string) string {
	e.t.Helper()
	key := "shagt_" + uuid.NewString()
	e.exec(`INSERT INTO agents (server_id, token_hash, pairing_secret_hash, pairing_expires_at, paired_at) VALUES ($1, $2, $2, $3, $3)`,
		server, token.Hash(key), e.clk.Now())
	return key
}

// terminalReady enables the terminal of a server and lets its program poll once.
func (e *env) terminalReady(server string) (agentKey, terminalKey string) {
	e.t.Helper()
	agentKey = e.storedAgent(server)
	terminalKey, _ = e.do("POST", "/agent/v1/terminal/enable", agentKey, nil).want(201).json()["terminal_token"].(string)
	e.pollTerminal(terminalKey)
	return agentKey, terminalKey
}

// pollTerminal does not wait: the caller has hung up already.
func (e *env) pollTerminal(key string) []any {
	e.t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan response, 1)
	go func() { done <- e.doContext(ctx, "10.9.9.9", "GET", "/agent/v1/terminal/poll", key, nil) }()
	select {
	case r := <-done:
		cancel()
		sessions, _ := r.want(200).json()["sessions"].([]any)
		return sessions
	case <-time.After(300 * time.Millisecond):
		cancel()
		sessions, _ := (<-done).want(200).json()["sessions"].([]any)
		return sessions
	}
}

func (e *env) openTerminal(user session, server string) string {
	e.t.Helper()
	id, _ := e.do("POST", "/api/v1/servers/"+server+"/terminal", user.access, obj{"password": testPassword}).want(201).json()["session_id"].(string)
	return id
}

func (e *env) terminalState(user session, server string) any {
	e.t.Helper()
	return e.serverJSON(user, server)["terminal"]
}

func TestTerminalStates(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner, admin := e.registerVerified("owner@serverhelm.test"), e.registerVerified("admin@serverhelm.test")
	server := e.createServer(owner, "Ev")
	e.addMember(server, admin, "admin")
	open := func() response {
		return e.do("POST", "/api/v1/servers/"+server+"/terminal", owner.access, obj{"password": testPassword})
	}

	open().wantError(409, "terminal_disabled")
	agent := e.pairedAgent(owner, server)
	first, _ := e.do("POST", "/agent/v1/terminal/enable", agent, nil).want(201).json()["terminal_token"].(string)
	if got := e.terminalState(owner, server); got != "offline" || !strings.HasPrefix(first, "shtrm_") {
		t.Errorf("state = %v, key %q", got, first)
	}
	open().wantError(409, "terminal_offline")
	e.pollTerminal(first)
	if got := e.terminalState(owner, server); got != "ready" {
		t.Errorf("state = %v", got)
	}
	if got := e.terminalState(admin, server); got != nil {
		t.Errorf("state for an admin = %v", got)
	}
	e.clk.Advance(90 * time.Second)
	if got := e.terminalState(owner, server); got != "offline" {
		t.Errorf("state after silence = %v", got)
	}

	// Each key opens only its own doors.
	e.do("GET", "/agent/v1/terminal/poll", agent, nil).wantError(401, "unauthorized")
	e.do("GET", "/agent/v1/terminal/poll", owner.access, nil).wantError(401, "unauthorized")
	e.do("POST", "/agent/v1/heartbeat", first, obj{}).wantError(401, "unauthorized")
	e.do("GET", "/api/v1/me", first, nil).wantError(401, "unauthorized")

	second, _ := e.do("POST", "/agent/v1/terminal/enable", agent, nil).want(201).json()["terminal_token"].(string)
	e.do("GET", "/agent/v1/terminal/poll", first, nil).wantError(401, "unauthorized")
	e.do("POST", "/agent/v1/terminal/disable", agent, nil).want(204)
	e.do("POST", "/agent/v1/terminal/disable", agent, nil).want(204)
	e.do("GET", "/agent/v1/terminal/poll", second, nil).wantError(401, "unauthorized")
	if n := len(e.auditRows("action = 'terminal.disabled'")); n != 1 {
		t.Errorf("%d records of disabling, want 1", n)
	}

	third, _ := e.do("POST", "/agent/v1/terminal/enable", agent, nil).want(201).json()["terminal_token"].(string)
	e.do("POST", "/api/v1/servers/"+server+"/agent/revoke", owner.access, nil).want(200)
	e.do("GET", "/agent/v1/terminal/poll", third, nil).wantError(401, "unauthorized")
	if got := e.terminalState(owner, server); got != "disabled" {
		t.Errorf("state after revoking the agent = %v", got)
	}
	if e.count(`SELECT count(*) FROM agents WHERE terminal_token_hash IN ($1, $2, $3)`, first, second, third) != 0 {
		t.Error("a key is stored as it is")
	}
}

func TestTerminalPassword(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	server := e.createServer(owner, "Ev")
	_, key := e.terminalReady(server)
	path := "/api/v1/servers/" + server + "/terminal"
	for range 5 {
		if got := e.do("POST", path, owner.access, obj{"password": "wrong password"}).wantError(401, "invalid_credentials")["message"]; got != "Parola hatalı." {
			t.Errorf("message = %v", got)
		}
	}
	e.do("POST", path, owner.access, obj{"password": testPassword}).wantError(429, "rate_limited")
	denied := e.auditRows("action = 'terminal.denied'")
	if len(denied) != 5 || denied[0].Metadata["reason"] != "password" {
		t.Errorf("denied = %+v", denied)
	}
	e.clk.Advance(15 * time.Minute)
	owner = e.login("owner@serverhelm.test", testPassword).session(200)
	e.pollTerminal(key)
	for range 20 { // right ones do not count as wrong, but there is a limit for them too
		e.openTerminal(owner, server)
	}
	e.do("POST", path, owner.access, obj{"password": testPassword}).wantError(429, "rate_limited")
}

func TestTerminalPermission(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner, admin, second := e.registerVerified("owner@serverhelm.test"), e.registerVerified("admin@serverhelm.test"), e.registerVerified("second@serverhelm.test")
	server := e.createServer(owner, "Ev")
	e.addMember(server, admin, "admin")
	e.addMember(server, second, "operator")
	e.terminalReady(server)
	path := "/api/v1/servers/" + server + "/members/" + admin.userID + "/permissions"
	read := func() obj { return e.do("GET", path, owner.access, nil).want(200).json() }
	put := func(role string, grants any, extra obj) response {
		body := obj{"role": role, "grants": grants}
		for k, v := range extra {
			body[k] = v
		}
		return e.do("PUT", path, owner.access, body)
	}
	wantTerminal := func(what string, allowed bool) {
		t.Helper()
		if got := read()["terminal"]; !reflect.DeepEqual(got, obj{"allowed": allowed, "can_change": true}) {
			t.Errorf("%s: terminal = %v", what, got)
		}
	}

	wantTerminal("preset", false)
	grants := read()["grants"]
	given := put("admin", grants, obj{"terminal": true}).want(200).json()
	if n, m := len(given["grants"].([]any)), len(given["grantable"].([]any)); n != 10 || m != 10 {
		t.Errorf("%d grants and %d grantable, want ten of each", n, m)
	}
	changes := e.auditRows("action = 'member.permissions_changed'")
	if len(changes) != 1 || !reflect.DeepEqual(changes[0].Metadata["changes"], obj{"terminal.open": obj{"old": "none", "new": "all"}}) {
		t.Errorf("records = %+v", changes)
	}
	e.openTerminal(admin, server)
	if got := e.terminalState(admin, server); got != "ready" {
		t.Errorf("state = %v", got)
	}

	put("admin", grants, nil).want(200) // an older app
	wantTerminal("left out", true)

	// An admin cannot pass it on, and it is not hidden as something else.
	member := "/api/v1/servers/" + server + "/members/" + second.userID + "/permissions"
	if got := e.do("GET", member, admin.access, nil).want(200).json()["terminal"]; !reflect.DeepEqual(got, obj{"allowed": false, "can_change": false}) {
		t.Errorf("for an admin: %v", got)
	}
	managing := list(obj{"code": "member.manage", "scope": "all"})
	e.do("PUT", member, admin.access, obj{"role": "operator", "grants": managing, "terminal": true}).wantError(403, "permission_ceiling")
	e.do("PUT", member, owner.access, obj{"role": "operator", "grants": list(obj{"code": "terminal.open", "scope": "all"})}).wantField("grants")
	e.do("PUT", member, owner.access, obj{"role": "operator", "grants": list(), "terminal": true}).wantField("terminal")

	put("admin", list(), nil).want(200)
	wantTerminal("without member.manage", false)
	put("admin", grants, obj{"terminal": true}).want(200)
	put("operator", grants, nil).want(200)
	wantTerminal("another preset", false)
	put("admin", grants, obj{"terminal": true}).want(200)
	put("admin", grants, obj{"terminal": false}).want(200)
	wantTerminal("switched off", false)
	e.do("POST", "/api/v1/servers/"+server+"/terminal", admin.access, obj{"password": testPassword}).wantError(403, "forbidden")
}

func TestTerminalStream(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner, other := e.registerVerified("owner@serverhelm.test"), e.registerVerified("other@serverhelm.test")
	server, foreign := e.createServer(owner, "Ev"), e.createServer(owner, "Yazlık")
	_, key := e.terminalReady(server)
	_, foreignKey := e.terminalReady(foreign)
	srv := httptest.NewServer(e.server)
	defer srv.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	dial := func(path, bearer string) (*websocket.Conn, int) {
		c, res, err := websocket.Dial(ctx, srv.URL+path, &websocket.DialOptions{HTTPHeader: http.Header{"Authorization": {"Bearer " + bearer}}}) //nolint:bodyclose // not needed, see Dial
		if err != nil {
			if res == nil {
				t.Fatal(err)
			}
			return nil, res.StatusCode
		}
		t.Cleanup(func() { _ = c.CloseNow() })
		return c, res.StatusCode
	}

	id := e.openTerminal(owner, server)
	if got := e.pollTerminal(key); !reflect.DeepEqual(got, []any{obj{"id": id}}) {
		t.Errorf("sessions = %v", got)
	}
	user, host := "/api/v1/terminal/"+id+"/stream", "/agent/v1/terminal/"+id+"/stream"
	for name, tt := range map[string]struct{ path, bearer string }{
		"another user": {user, other.access}, "another server": {host, foreignKey},
		"another login": {user, e.login("owner@serverhelm.test", testPassword).session(200).access},
	} {
		if _, status := dial(tt.path, tt.bearer); status != 404 {
			t.Errorf("%s gets %d, want 404", name, status)
		}
	}
	phone, _ := dial(user, owner.access)
	program, _ := dial(host, key)
	if phone == nil || program == nil {
		t.Fatal("not connected")
	}
	const typed = "typed by the user"
	if err := phone.Write(ctx, websocket.MessageBinary, []byte(typed)); err != nil {
		t.Fatal(err)
	}
	if _, data, err := program.Read(ctx); err != nil || string(data) != typed {
		t.Fatalf("program read %q, %v", data, err)
	}
	if err := program.Write(ctx, websocket.MessageBinary, []byte(typed)); err != nil {
		t.Fatal(err)
	}
	if _, data, err := phone.Read(ctx); err != nil || string(data) != typed {
		t.Fatalf("phone read %q, %v", data, err)
	}

	// Signing out on the phone ends the terminal within ten seconds.
	e.do("POST", "/api/v1/auth/logout", "", obj{"refresh_token": owner.refresh}).want(204)
	if err := e.clk.AwaitTimers(ctx, 1); err != nil {
		t.Fatal(err)
	}
	e.clk.Advance(5 * time.Second)
	if _, data, err := phone.Read(ctx); err != nil || string(data) != `{"type":"closed","reason":"access_revoked"}` {
		t.Errorf("last message = %q, %v", data, err)
	}
	e.terminals.Close()
	closed := e.auditRows("action = 'terminal.closed'")
	if len(closed) != 1 || !reflect.DeepEqual(closed[0].Metadata, obj{"name": "Ev", "session_id": id, "reason": "access_revoked", "duration_s": 5.0}) {
		t.Errorf("records = %+v", closed)
	}
	if strings.Contains(e.logs.String(), typed) || e.count(`SELECT count(*) FROM audit_logs WHERE metadata::text LIKE '%' || $1 || '%'`, typed) != 0 {
		t.Error("what was typed is stored")
	}
}

// The program is usually waiting already, next to the agent, when somebody opens a terminal.
func TestOpeningWakesTheProgram(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	server := e.createServer(owner, "Ev")
	_, key := e.terminalReady(server)
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	polled := make(chan response, 1)
	go func() { polled <- e.doContext(ctx, "10.9.9.9", "GET", "/agent/v1/terminal/poll", key, nil) }()
	if err := e.clk.AwaitTimers(ctx, 1); err != nil {
		t.Fatal(err)
	}
	id := e.openTerminal(owner, server)
	select {
	case r := <-polled:
		if got := r.want(200).json()["sessions"]; !reflect.DeepEqual(got, list(obj{"id": id})) {
			t.Errorf("sessions = %v", got)
		}
	case <-ctx.Done():
		t.Error("the poll did not wake up")
	}
}

func TestTerminalOutlivesItsServer(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	server := e.createServer(owner, "Ev")
	e.terminalReady(server)
	e.openTerminal(owner, server)
	e.do("DELETE", "/api/v1/servers/"+server, owner.access, nil).want(204)
	e.terminals.Close()
	if closed := e.auditRows("action = 'terminal.closed' AND server_id IS NULL"); len(closed) != 1 {
		t.Errorf("records = %+v", closed)
	}
}
