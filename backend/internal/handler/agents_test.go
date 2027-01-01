package handler_test

import (
	"context"
	"errors"
	"maps"
	"reflect"
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

type pairing struct {
	code, secret string
}

func (e *env) startPairing() pairing {
	e.t.Helper()
	v := e.do("POST", "/agent/v1/pair/start", "", obj{"version": "0.1.0", "os_info": "Ubuntu 24.04"}).want(201).json()
	return pairing{code: v["code"].(string), secret: v["pairing_secret"].(string)}
}

func (e *env) pair(owner session, serverID, code string) response {
	e.t.Helper()
	return e.do("POST", "/api/v1/servers/"+serverID+"/pair", owner.access, obj{"code": code})
}

func (e *env) revoke(owner session, serverID string) response {
	e.t.Helper()
	return e.do("POST", "/api/v1/servers/"+serverID+"/agent/revoke", owner.access, nil)
}

func (e *env) pairStatus(secret string) response {
	e.t.Helper()
	return e.do("GET", "/agent/v1/pair/status", secret, nil)
}

// pollStatus asks for the pairing status in the background.
func (e *env) pollStatus(ctx context.Context, secret string) <-chan response {
	answer := make(chan response, 1)
	go func() { answer <- e.doContext(ctx, "192.0.2.50", "GET", "/agent/v1/pair/status", secret, nil) }()
	return answer
}

// answer returns what a background request got.
func (e *env) answer(pending <-chan response) response {
	e.t.Helper()
	select {
	case r := <-pending:
		return r
	case <-time.After(20 * time.Second):
		e.t.Fatal("the request is still waiting")
		return response{}
	}
}

// awaitPolls blocks until exactly n long-polls have found no news and wait for it.
func (e *env) awaitPolls(n int) {
	e.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	if err := e.clk.AwaitTimers(ctx, n); err != nil {
		e.t.Fatal(err)
	}
}

func (r response) agentKey() string {
	r.t.Helper()
	v := r.want(200).json()
	key, _ := v["agent_token"].(string)
	if v["status"] != "approved" || key == "" {
		r.t.Fatalf("pairing status = %v, want approved with a key", v)
	}
	return key
}

func (r response) wantStatus(status string) {
	r.t.Helper()
	if v := r.want(200).json(); !reflect.DeepEqual(v, obj{"status": status}) {
		r.t.Fatalf("pairing status = %v, want only %s", v, status)
	}
}

// pairedAgent runs a whole pairing and returns the agent key.
func (e *env) pairedAgent(owner session, serverID string) string {
	e.t.Helper()
	p := e.startPairing()
	e.pair(owner, serverID, p.code).want(200)
	return e.pairStatus(p.secret).agentKey()
}

func (e *env) heartbeat(key string) response {
	e.t.Helper()
	return e.do("POST", "/agent/v1/heartbeat", key, obj{"version": "0.1.0", "os_info": "Ubuntu 24.04", "booted_at": "2026-01-19T12:00:00Z"})
}

func (e *env) serverJSON(owner session, serverID string) obj {
	e.t.Helper()
	return e.do("GET", "/api/v1/servers/"+serverID, owner.access, nil).want(200).json()
}

type statusEvent struct {
	Status string
	At     time.Time
}

// statusEvents returns a server's events in time order.
func (e *env) statusEvents(serverID string) []statusEvent {
	e.t.Helper()
	rows, err := e.pool.Query(context.Background(), `SELECT status, occurred_at FROM server_status_events WHERE server_id = $1 ORDER BY occurred_at, status DESC`, serverID)
	if err != nil {
		e.t.Fatal(err)
	}
	defer rows.Close()
	out := []statusEvent{}
	for rows.Next() {
		var ev statusEvent
		if err := rows.Scan(&ev.Status, &ev.At); err != nil {
			e.t.Fatal(err)
		}
		ev.At = ev.At.UTC()
		out = append(out, ev)
	}
	if err := rows.Err(); err != nil {
		e.t.Fatal(err)
	}
	return out
}

func (e *env) wantEvents(serverID string, want ...statusEvent) {
	e.t.Helper()
	if want == nil {
		want = []statusEvent{}
	}
	if got := e.statusEvents(serverID); !reflect.DeepEqual(got, want) {
		e.t.Fatalf("status events = %v, want %v", got, want)
	}
}

func TestPairing(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev Sunucusu")

	r := e.do("POST", "/agent/v1/pair/start", "", obj{"version": "0.1.0", "os_info": "Ubuntu 24.04"}).want(201)
	v := r.json()
	if got := keys(v); !reflect.DeepEqual(got, []string{"code", "expires_at", "pairing_secret"}) || v["expires_at"] != "2026-01-31T12:10:00Z" {
		t.Errorf("pair/start = %v", v)
	}
	if r.header.Get("Cache-Control") != "no-store" {
		t.Error("pair/start may be cached")
	}
	p := pairing{code: v["code"].(string), secret: v["pairing_secret"].(string)}
	if !regexp.MustCompile(`^[2-9A-HJKMNP-Z]{4}-[2-9A-HJKMNP-Z]{4}$`).MatchString(p.code) {
		t.Errorf("code = %q", p.code)
	}
	raw := strings.ReplaceAll(p.code, "-", "")

	// Lower case without the dash is what a person may type.
	e.clk.Advance(10*time.Minute - time.Second)
	paired := e.doFrom("192.0.2.5", "POST", "/api/v1/servers/"+id+"/pair", owner.access, obj{"code": " " + strings.ToLower(raw)}).want(200).json()
	if want := e.serverJSON(owner, id); !reflect.DeepEqual(paired, want) || paired["status"] != "pending" || paired["agent_version"] != "0.1.0" ||
		paired["agent_paired"] != false { // the agent has not fetched its key yet, so another one may still pair
		t.Errorf("pair = %v, want %v", paired, want)
	}
	var agentID string
	e.query(&agentID, `SELECT id FROM agents WHERE server_id = $1 AND paired_at = $2 AND pairing_code_hash IS NULL AND token_hash IS NULL`, id, e.clk.Now())
	want := []auditRow{{
		Actor: &owner.userID, Server: &id, Target: &agentID, Action: "agent.paired", Result: "success", Type: "agent",
		IP: "192.0.2.5", Metadata: obj{"name": "Ev Sunucusu"}, CreatedAt: e.clk.Now(),
	}}
	if rows := e.auditRows("action LIKE 'agent.%'"); !reflect.DeepEqual(rows, want) {
		t.Errorf("audit = %+v", rows)
	}

	// An approval in time counts, even when the agent asks after the code expired.
	e.clk.Advance(time.Minute)
	r = e.pairStatus(p.secret)
	key := r.agentKey()
	if v := r.json(); len(v) != 3 || v["server_name"] != "Ev Sunucusu" || !regexp.MustCompile(`^shagt_[A-Za-z0-9_-]{43}$`).MatchString(key) {
		t.Errorf("approved = %v", v)
	}
	if r.header.Get("Cache-Control") != "no-store" {
		t.Error("the agent key may be cached")
	}
	if v := e.serverJSON(owner, id); v["agent_paired"] != true || v["health"] != "pending" {
		t.Errorf("server before the first heartbeat = %v", v)
	}
	e.pairStatus(p.secret).wantError(401, "unauthorized")

	// Only hashes are stored, and the short code's hash depends on the pepper.
	if n := e.count(`SELECT count(*) FROM agents WHERE token_hash = $1 AND pairing_secret_hash = $2`, token.Hash(key), token.Hash(p.secret)); n != 1 {
		t.Error("key and secret are not stored as SHA-256")
	}
	other := e.startPairing()
	for _, code := range []string{other.code, strings.ReplaceAll(other.code, "-", "")} {
		if n := e.count(`SELECT count(*) FROM agents WHERE pairing_code_hash IN ($1, $2)`, code, token.Hash(code)); n != 0 {
			t.Error("pairing code stored in plain text or without the pepper")
		}
	}

	e.heartbeat(key).want(200)
	var audited string
	e.query(&audited, `SELECT coalesce(string_agg(metadata::text, ' '), '') FROM audit_logs`)
	for name, secret := range map[string]string{"code": p.code, "bare code": raw, "pairing secret": p.secret, "agent key": key} {
		if strings.Contains(e.logs.String(), secret) || strings.Contains(audited, secret) {
			t.Errorf("%s was logged or audited", name)
		}
	}
}

func TestPairingCodeErrorsLookTheSame(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	used := e.startPairing()
	e.pair(owner, e.createServer(owner, "Diğer"), used.code).want(200)
	expired := e.startPairing()
	e.clk.Advance(10 * time.Minute)
	id := e.createServer(owner, "Ev")
	valid := e.startPairing()

	want := e.pair(owner, id, "2222-2222").wantError(404, "pairing_code_invalid")
	for name, code := range map[string]string{
		"expired": expired.code, "used": used.code, "empty": "", "short": valid.code[:4], "long": valid.code + "2", "NUL": "a\x00b",
	} {
		if got := e.pair(owner, id, code).wantError(404, "pairing_code_invalid"); !reflect.DeepEqual(got, want) {
			t.Errorf("%s code can be told apart: %v", name, got)
		}
	}
	e.pairStatus(expired.secret).wantStatus("expired")
	if rows := e.auditRows("server_id = $1 AND action <> 'server.created'", id); len(rows) != 0 {
		t.Errorf("failed pairings were audited: %+v", rows)
	}

	path := "/api/v1/servers/" + id
	e.clk.Advance(time.Minute) // a new window for the rate limit
	for _, body := range []any{nil, obj{"code": 5}} {
		e.do("POST", path+"/pair", owner.access, body).wantError(400, "bad_request")
	}
	e.do("POST", "/api/v1/servers/nope/pair", owner.access, obj{"code": valid.code}).wantError(400, "bad_request")
	e.do("POST", "/api/v1/servers/nope/agent/revoke", owner.access, nil).wantError(400, "bad_request")
	e.pair(owner, id, valid.code).want(200)
}

func TestStartPairingInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	for _, body := range []any{nil, "text", obj{"version": 1}} {
		e.do("POST", "/agent/v1/pair/start", "", body).wantError(400, "bad_request")
	}
	e.do("POST", "/agent/v1/pair/start", "", obj{"version": "0.1.0\x00" + strings.Repeat("ş", 300)}).want(201)
	e.do("POST", "/agent/v1/pair/start", "", obj{}).want(201)
	if n := e.count(`SELECT count(*) FROM agents WHERE version IS NULL OR char_length(version) = 200`); n != 2 {
		t.Errorf("%d versions were stored cleanly, want 2", n)
	}
}

// Random codes may collide with one that is still stored.
func TestStartPairingDrawsAnotherCode(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	e.exec(`CREATE SEQUENCE draws`)
	e.exec(`CREATE FUNCTION collide() RETURNS trigger LANGUAGE plpgsql AS $$
		BEGIN
			IF nextval('draws') <= 2 THEN RAISE unique_violation; END IF;
			RETURN NEW;
		END $$`)
	e.exec(`CREATE TRIGGER collide BEFORE INSERT ON agents FOR EACH ROW EXECUTE FUNCTION collide()`)
	e.startPairing()

	e.exec(`ALTER SEQUENCE draws RESTART`)
	e.exec(`ALTER TABLE agents ADD CONSTRAINT block_writes CHECK (false) NOT VALID`)
	e.do("POST", "/agent/v1/pair/start", "", obj{}).wantError(500, "internal")
}

func TestPairingStatusWaits(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	p := e.startPairing()
	ctx := context.Background()

	// Nothing happens for 25 s.
	poll := e.pollStatus(ctx, p.secret)
	e.awaitPolls(1)
	e.clk.Advance(25*time.Second - time.Millisecond)
	e.awaitPolls(1)
	e.clk.Advance(time.Millisecond)
	e.answer(poll).wantStatus("pending")

	// A client that hangs up ends its wait and does not use up the key.
	hangUp, cancel := context.WithCancel(ctx)
	poll = e.pollStatus(hangUp, p.secret)
	e.awaitPolls(1)
	cancel()
	e.answer(poll)
	e.awaitPolls(0)

	// The approval answers a waiting request at once.
	poll = e.pollStatus(ctx, p.secret)
	e.awaitPolls(1)
	e.pair(owner, id, p.code).want(200)
	e.answer(poll).agentKey()

	// The code expires during the wait.
	p = e.startPairing()
	e.clk.Advance(10*time.Minute - 10*time.Second)
	poll = e.pollStatus(ctx, p.secret)
	e.awaitPolls(1)
	e.clk.Advance(10 * time.Second)
	e.answer(poll).wantStatus("expired")

	// A shutdown does not wait for polls.
	p = e.startPairing()
	poll = e.pollStatus(ctx, p.secret)
	e.awaitPolls(1)
	e.polls.Close()
	e.answer(poll).wantStatus("pending")
	e.pairStatus(p.secret).wantStatus("pending")
}

func TestAgentKeyIsDeliveredOnce(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")

	for name, waiting := range map[string]bool{"requests that wait for the approval": true, "requests after the approval": false} {
		id := e.createServer(owner, "Ev")
		p := e.startPairing()
		var polls []<-chan response
		send := func() {
			for range 8 {
				polls = append(polls, e.pollStatus(context.Background(), p.secret))
			}
		}
		if waiting {
			send()
			e.awaitPolls(len(polls))
		}
		e.pair(owner, id, p.code).want(200)
		if !waiting {
			send()
		}
		var delivered []string
		for _, poll := range polls {
			if r := e.answer(poll); r.status == 200 {
				delivered = append(delivered, r.agentKey())
			} else {
				r.wantError(401, "unauthorized")
			}
		}
		if len(delivered) != 1 {
			t.Fatalf("%s: %d keys delivered, want 1", name, len(delivered))
		}
		e.heartbeat(delivered[0]).want(200)
	}
}

func TestPairServerThatHasAnAgent(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")

	// An agent that never received its key gives way to a new one, but only if the
	// new pairing succeeds.
	lost, next := e.startPairing(), e.startPairing()
	e.pair(owner, id, lost.code).want(200)
	e.pair(owner, id, "2222-2222").wantError(404, "pairing_code_invalid")
	if n := e.count(`SELECT count(*) FROM agents WHERE revoked_at IS NOT NULL`); n != 0 {
		t.Error("a failed pairing revoked the waiting agent")
	}
	e.pair(owner, id, next.code).want(200)
	e.pairStatus(lost.secret).wantError(401, "unauthorized")
	key := e.pairStatus(next.secret).agentKey()

	// An agent with a key must be revoked first, whatever the code is.
	third := e.startPairing()
	e.pair(owner, id, third.code).wantError(409, "server_already_paired")
	e.pair(owner, id, "2222-2222").wantError(409, "server_already_paired")
	e.heartbeat(key).want(200)

	// The rejected code can still be used elsewhere.
	e.pair(owner, e.createServer(owner, "Diğer"), third.code).want(200)
	if rows := e.auditRows("action LIKE 'agent.%'"); len(rows) != 3 {
		t.Errorf("audit = %+v, want the three successful pairings", rows)
	}
}

func TestPairingCodeIsUsedOnce(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	ids := []string{e.createServer(owner, "Bir"), e.createServer(owner, "İki"), e.createServer(owner, "Üç")}
	p := e.startPairing()

	answers := make(chan response, len(ids))
	for _, id := range ids {
		go func() {
			answers <- e.doFrom("192.0.2.51", "POST", "/api/v1/servers/"+id+"/pair", owner.access, obj{"code": p.code})
		}()
	}
	paired := 0
	for range ids {
		if r := e.answer(answers); r.status == 200 {
			paired++
		} else {
			r.wantError(404, "pairing_code_invalid")
		}
	}
	if paired != 1 || e.count(`SELECT count(*) FROM audit_logs WHERE action = 'agent.paired'`) != 1 {
		t.Errorf("one code paired %d servers", paired)
	}
}

func TestPairingRateLimits(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	body := obj{"version": "0.1.0", "os_info": "Ubuntu 24.04"}
	for range 10 {
		e.doFrom("192.0.2.1", "POST", "/agent/v1/pair/start", "", body).want(201)
	}
	r := e.doFrom("192.0.2.1", "POST", "/agent/v1/pair/start", "", body)
	r.wantError(429, "rate_limited")
	if got := r.header.Get("Retry-After"); got != "3600" {
		t.Errorf("pair/start Retry-After = %q", got)
	}
	e.doFrom("192.0.2.2", "POST", "/agent/v1/pair/start", "", body).want(201)
	e.clk.Advance(time.Hour)
	e.doFrom("192.0.2.1", "POST", "/agent/v1/pair/start", "", body).want(201)

	// Per user, over all servers and addresses, so guessing codes does not scale.
	owner := e.registerVerified("a@serverhelm.test")
	other := e.registerVerified("b@serverhelm.test")
	ids := []string{e.createServer(owner, "Bir"), e.createServer(owner, "İki")}
	for i := range 10 {
		e.pair(owner, ids[i%2], "2222-2222").wantError(404, "pairing_code_invalid")
	}
	p := e.startPairing()
	r = e.pair(owner, ids[0], p.code)
	r.wantError(429, "rate_limited")
	if got := r.header.Get("Retry-After"); got != "60" {
		t.Errorf("pair Retry-After = %q", got)
	}
	e.pair(other, e.createServer(other, "Üç"), "2222-2222").wantError(404, "pairing_code_invalid")
	e.serverJSON(owner, ids[0]) // other endpoints still answer
	e.clk.Advance(time.Minute)
	e.pair(owner, ids[0], p.code).want(200)
}

func TestAgentRouteAccess(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	revokedID, deletedID, activeID := e.createServer(owner, "Bir"), e.createServer(owner, "İki"), e.createServer(owner, "Üç")
	revoked, deleted, active := e.pairedAgent(owner, revokedID), e.pairedAgent(owner, deletedID), e.pairedAgent(owner, activeID)
	e.revoke(owner, revokedID).want(200)
	e.do("DELETE", "/api/v1/servers/"+deletedID, owner.access, nil).want(204)
	secret := e.startPairing().secret
	e.polls.Close() // long-polls answer at once

	for _, rt := range e.api.AgentRoutes() {
		if !strings.HasPrefix(rt.Path, "/agent/v1/") {
			t.Errorf("%s is not an agent path", rt.Path)
		}
		call := func(bearer string) response { return e.do(rt.Method, unknownPath(rt), bearer, obj{}) }
		switch rt.Access {
		case handler.AccessPublic:
		case handler.AccessPairing:
			for _, bearer := range []string{"", "unknown", owner.access, active, revoked} {
				call(bearer).wantError(401, "unauthorized")
			}
		case handler.AccessAgent:
			for _, bearer := range []string{"", "unknown", owner.access, owner.refresh, secret} {
				call(bearer).wantError(401, "unauthorized")
			}
			for _, bearer := range []string{"shagt_", "shagt_unknown", revoked, deleted} {
				call(bearer).wantError(401, "agent_revoked")
			}
			if r := call(active); r.status == 401 {
				t.Errorf("%s rejects a valid agent key", rt.Path)
			}
		case handler.AccessTerminal: // TestTerminalStates has a valid key
			for _, bearer := range []string{"", "unknown", "shtrm_unknown", owner.access, secret, active} {
				call(bearer).wantError(401, "unauthorized")
			}
		default:
			t.Errorf("%s admits users", rt.Path)
		}
	}
}

func TestHeartbeat(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	other := e.createServer(owner, "Diğer")
	key := e.pairedAgent(owner, id)
	e.wantEvents(id)

	e.clk.Advance(5 * time.Second)
	first := e.clk.Now()
	if v := e.heartbeat(key).want(200).json(); !reflect.DeepEqual(v, obj{"server_time": "2026-01-31T12:00:05Z"}) {
		t.Errorf("heartbeat = %v", v)
	}
	v := e.serverJSON(owner, id)
	if v["status"] != "online" || v["health"] != "ok" || v["last_seen_at"] != "2026-01-31T12:00:05Z" ||
		v["booted_at"] != "2026-01-19T12:00:00Z" || v["os_info"] != "Ubuntu 24.04" || v["agent_version"] != "0.1.0" {
		t.Errorf("server = %v", v)
	}
	if v := e.serverJSON(owner, other); v["status"] != "pending" || v["last_seen_at"] != nil {
		t.Errorf("another server changed: %v", v)
	}

	// Values follow the agent; odd ones are cleaned, because rejecting them would
	// make a living server look offline. An online server gets no second event.
	e.clk.Advance(30 * time.Second)
	e.do("POST", "/agent/v1/heartbeat", key, obj{"version": "0.2.0\x00", "os_info": strings.Repeat("ş", 300), "booted_at": nil}).want(200)
	v = e.serverJSON(owner, id)
	if v["agent_version"] != "0.2.0" || v["os_info"] != strings.Repeat("ş", 200) || v["booted_at"] != nil || v["last_seen_at"] != "2026-01-31T12:00:35Z" {
		t.Errorf("server = %v", v)
	}
	if n := e.count(`SELECT count(*) FROM agents WHERE last_heartbeat_at = $1`, e.clk.Now()); n != 1 {
		t.Error("last_heartbeat_at was not updated")
	}
	e.wantEvents(id, statusEvent{"online", first})

	for _, body := range []any{nil, "text", obj{"booted_at": "yesterday"}, obj{"version": 1}} {
		e.do("POST", "/agent/v1/heartbeat", key, body).wantError(400, "bad_request")
	}
}

func TestHeartbeatSystem(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	send := func(system any) any {
		t.Helper()
		e.do("POST", "/agent/v1/heartbeat", key, obj{"version": "1.3.0", "os_info": "Ubuntu 24.04", "booted_at": nil, "system": system}).want(200)
		v := e.serverJSON(owner, id)
		if v["status"] != "online" {
			t.Errorf("status = %v", v["status"])
		}
		return v["system"]
	}
	full := func(changes obj) obj {
		v := obj{
			"ping_ms": 42.0, "power": obj{"on_battery": true, "battery_pct": 64.5, "battery_health_pct": 73.0},
			"mem_used_bytes": 4509715661.0, "mem_total_bytes": 14495514624.0,
			"disk_used_bytes": 24696061952.0, "disk_total_bytes": 500363689984.0, "reboot_required": true,
		}
		maps.Copy(v, changes)
		return v
	}
	noSpeed := obj{"net_rx_bps": nil, "net_tx_bps": nil}
	for name, tt := range map[string]struct{ sent, want obj }{
		"everything":       {nil, nil},
		"no battery":       {obj{"power": nil}, obj{"power": nil}},
		"health unknown":   {obj{"power": obj{"on_battery": false, "battery_pct": 100}}, obj{"power": obj{"on_battery": false, "battery_pct": 100.0, "battery_health_pct": nil}}},
		"bad health":       {obj{"power": obj{"on_battery": false, "battery_pct": 100, "battery_health_pct": 101}}, obj{"power": obj{"on_battery": false, "battery_pct": 100.0, "battery_health_pct": nil}}},
		"bad charge":       {obj{"power": obj{"on_battery": false, "battery_pct": -1}}, obj{"power": nil}},
		"no time":          {obj{"ping_ms": 0}, obj{"ping_ms": nil}},
		"too long":         {obj{"ping_ms": 3001}, obj{"ping_ms": nil}},
		"wrong type":       {obj{"ping_ms": "fast"}, obj{"ping_ms": nil}},
		"more than it has": {obj{"mem_used_bytes": 2, "mem_total_bytes": 1}, obj{"mem_used_bytes": nil, "mem_total_bytes": nil}},
		"no total":         {obj{"disk_total_bytes": nil}, obj{"disk_used_bytes": nil, "disk_total_bytes": nil}},
	} {
		want := full(tt.want)
		maps.Copy(want, noSpeed)
		if got := send(full(tt.sent)); !reflect.DeepEqual(got, want) {
			t.Errorf("%s: system =\n%v, want\n%v", name, got, want)
		}
	}
	for name, system := range map[string]any{"old agent": nil, "empty": obj{}, "text": "none"} {
		send(full(nil))
		if got := send(system); got != nil {
			t.Errorf("%s: system = %v, want null", name, got)
		}
	}
	send(full(nil))
	e.heartbeat(key).want(200) // has no such field
	if got := e.serverJSON(owner, id)["system"]; got != nil {
		t.Errorf("system = %v after a heartbeat without it", got)
	}
}

func TestConcurrentHeartbeats(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	answers := make(chan response, 8)
	for range cap(answers) {
		go func() { answers <- e.doFrom("192.0.2.52", "POST", "/agent/v1/heartbeat", key, obj{}) }()
	}
	for range cap(answers) {
		e.answer(answers).want(200)
	}
	e.wantEvents(id, statusEvent{"online", e.clk.Now()})
}

func TestOfflineDetection(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	silent, alive, unpaired := e.createServer(owner, "Sessiz"), e.createServer(owner, "Canlı"), e.createServer(owner, "Yeni")
	silentKey, aliveKey := e.pairedAgent(owner, silent), e.pairedAgent(owner, alive)
	detect := func() {
		t.Helper()
		if err := e.agents.MarkSilentOffline(context.Background()); err != nil {
			t.Fatal(err)
		}
	}

	online := e.clk.Now()
	e.heartbeat(silentKey).want(200)
	e.heartbeat(aliveKey).want(200)
	e.clk.Advance(30 * time.Second)
	last := e.clk.Now()
	e.heartbeat(silentKey).want(200)

	e.clk.Advance(89 * time.Second)
	e.heartbeat(aliveKey).want(200)
	detect()
	e.wantEvents(silent, statusEvent{"online", online})

	e.clk.Advance(2 * time.Second)
	detect()
	detect() // only a change is an event
	e.wantEvents(silent, statusEvent{"online", online}, statusEvent{"offline", last})
	if v := e.serverJSON(owner, silent); v["status"] != "offline" || v["health"] != "offline" || v["last_seen_at"] != "2026-01-31T12:00:30Z" {
		t.Errorf("silent server = %v", v)
	}
	e.wantEvents(alive, statusEvent{"online", online})
	e.wantEvents(unpaired)
	if v := e.serverJSON(owner, unpaired); v["status"] != "pending" {
		t.Errorf("unpaired server = %v", v)
	}

	e.clk.Advance(time.Hour)
	e.heartbeat(silentKey).want(200)
	e.wantEvents(silent, statusEvent{"online", online}, statusEvent{"offline", last}, statusEvent{"online", e.clk.Now()})
}

func TestRevokeAgent(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id, other := e.createServer(owner, "Ev Sunucusu"), e.createServer(owner, "Diğer")
	e.addMember(id, operator, "operator")
	key := e.pairedAgent(owner, id)
	online := e.clk.Now()
	e.heartbeat(key).want(200)

	minecraft, jellyfin := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "running")
	unfinished := map[string]auditRow{}
	for _, c := range []struct{ service, name, action, status string }{
		{minecraft, "minecraft", "restart", "queued"}, {jellyfin, "jellyfin", "stop", "acked"}, {jellyfin, "jellyfin", "logs_tail", "sent"},
	} {
		commandID := e.storedCommand(operator, id, c.service, c.action, c.status)
		unfinished[commandID] = auditRow{
			Actor: &operator.userID, Server: &id, Target: &c.service, Action: "command.finished", Result: "failed", Type: "service",
			Metadata: obj{"service_name": c.name, "action": c.action, "command_id": commandID, "status": "timeout"},
		}
	}
	e.storedCommand(operator, id, minecraft, "start", "succeeded")
	e.storedCommand(operator, other, e.service(other, "minecraft", "running"), "start", "queued")

	e.clk.Advance(20 * time.Second)
	revokedAt := e.clk.Now()
	v := e.doFrom("192.0.2.8", "POST", "/api/v1/servers/"+id+"/agent/revoke", owner.access, nil).want(200).json()
	if want := e.serverJSON(owner, id); !reflect.DeepEqual(v, want) || v["status"] != "pending" || v["health"] != "pending" || v["agent_version"] != nil || v["agent_paired"] != false {
		t.Errorf("revoke = %v, want %v", v, want)
	}
	// Like every offline event it carries the time of the last heartbeat.
	e.wantEvents(id, statusEvent{"online", online}, statusEvent{"offline", online})

	rows := e.auditRows("created_at = $1", revokedAt)
	if len(rows) != 1+len(unfinished) {
		t.Fatalf("audit = %+v", rows)
	}
	var agentID string
	e.query(&agentID, `SELECT id FROM agents WHERE server_id = $1 AND revoked_at = $2`, id, revokedAt)
	for _, row := range rows {
		want := auditRow{
			Actor: &owner.userID, Server: &id, Target: &agentID, Action: "agent.revoked", Result: "success", Type: "agent",
			IP: "192.0.2.8", Metadata: obj{"name": "Ev Sunucusu"},
		}
		if commandID, ok := row.Metadata["command_id"].(string); ok {
			want = unfinished[commandID]
		}
		want.CreatedAt = revokedAt
		if !reflect.DeepEqual(row, want) {
			t.Errorf("audit = %+v, want %+v", row, want)
		}
	}
	if n := e.count(`SELECT count(*) FROM commands WHERE server_id = $1 AND status = 'timeout' AND finished_at = $2`, id, revokedAt); n != 3 {
		t.Errorf("%d commands timed out, want 3", n)
	}
	if n := e.count(`SELECT count(*) FROM commands WHERE status IN ('succeeded', 'queued') AND finished_at IS NULL`); n != 2 {
		t.Error("finished commands or those of another server changed")
	}

	// The old key is dead and cannot bring the server back.
	e.heartbeat(key).wantError(401, "agent_revoked")
	e.clk.Advance(10 * time.Minute)
	if err := e.agents.MarkSilentOffline(context.Background()); err != nil {
		t.Fatal(err)
	}
	if v := e.serverJSON(owner, id); v["status"] != "pending" || len(e.statusEvents(id)) != 2 {
		t.Errorf("revoked server = %v", v)
	}

	// Nothing left to revoke: same answer, no record.
	e.revoke(owner, id).want(200)
	if rows := e.auditRows("action = 'agent.revoked'"); len(rows) != 1 {
		t.Errorf("audit = %+v", rows)
	}

	// Pairing again keeps services and members.
	newKey := e.pairedAgent(owner, id)
	e.heartbeat(newKey).want(200)
	e.heartbeat(key).wantError(401, "agent_revoked")
	if v := e.serverJSON(owner, id); v["status"] != "online" || v["service_count"] != 2.0 || v["member_count"] != 2.0 {
		t.Errorf("server after pairing again = %v", v)
	}
	e.wantEvents(id, statusEvent{"online", online}, statusEvent{"offline", online}, statusEvent{"online", e.clk.Now()})
}

func TestRevokeAgentThatIsNotOnline(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")

	// Approved, but the key was never fetched.
	waiting := e.createServer(owner, "Bekleyen")
	p := e.startPairing()
	e.pair(owner, waiting, p.code).want(200)
	e.revoke(owner, waiting).want(200)
	e.pairStatus(p.secret).wantError(401, "unauthorized")
	e.wantEvents(waiting)

	// Already offline: the outage has its event.
	offline := e.createServer(owner, "Kapalı")
	key := e.pairedAgent(owner, offline)
	seen := e.clk.Now()
	e.heartbeat(key).want(200)
	e.clk.Advance(2 * time.Minute)
	if err := e.agents.MarkSilentOffline(context.Background()); err != nil {
		t.Fatal(err)
	}
	if v := e.revoke(owner, offline).want(200).json(); v["status"] != "pending" {
		t.Errorf("revoke = %v", v)
	}
	e.wantEvents(offline, statusEvent{"online", seen}, statusEvent{"offline", seen})
	if rows := e.auditRows("action = 'agent.revoked'"); len(rows) != 2 {
		t.Errorf("audit = %+v", rows)
	}
}

// A request that was authenticated before the agent was revoked or its server deleted
// arrives too late.
func TestLateAgentRequests(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	ctx := context.Background()
	e.polls.Close() // a poll that is wrongly admitted answers at once
	command := uuid.New()
	requests := map[string]func(agent service.AgentPrincipal) error{
		"heartbeat": func(agent service.AgentPrincipal) error {
			_, err := e.agents.Heartbeat(ctx, agent, service.Heartbeat{})
			return err
		},
		"metrics": func(agent service.AgentPrincipal) error {
			_, err := e.metrics.Ingest(ctx, agent, []service.Sample{{
				TS: e.clk.Now(), CPUPct: new(34.0), MemPct: new(61.0), DiskPct: new(72.0), NetRxBps: new(int64(1)), NetTxBps: new(int64(1)),
			}})
			return err
		},
		"sync": func(agent service.AgentPrincipal) error { return e.services.Sync(ctx, agent, nil) },
		"poll": func(agent service.AgentPrincipal) error {
			_, err := e.commands.Poll(ctx, agent)
			return err
		},
		"ack": func(agent service.AgentPrincipal) error { return e.commands.Ack(ctx, agent, command) },
		"result": func(agent service.AgentPrincipal) error {
			return e.commands.Finish(ctx, agent, command, service.CommandResult{Outcome: service.CommandFailed})
		},
	}
	for name, end := range map[string]func(id string){
		"revoked": func(id string) { e.revoke(owner, id).want(200) },
		"deleted": func(id string) { e.do("DELETE", "/api/v1/servers/"+id, owner.access, nil).want(204) },
	} {
		id := e.createServer(owner, "Ev")
		key := e.pairedAgent(owner, id)
		e.service(id, "minecraft", "running")
		agent, err := e.agents.Authenticate(ctx, key)
		if err != nil {
			t.Fatal(err)
		}
		end(id)
		if _, err := e.agents.Authenticate(ctx, key); !errors.Is(err, apperr.New(apperr.CodeAgentRevoked)) {
			t.Errorf("%s: key still works: err = %v", name, err)
		}
		for request, send := range requests {
			if err := send(agent); !errors.Is(err, apperr.New(apperr.CodeAgentRevoked)) {
				t.Errorf("%s: %s: err = %v", name, request, err)
			}
		}
	}
	if e.count(`SELECT count(*) FROM servers WHERE status <> 'pending'`) != 0 || e.count(`SELECT count(*) FROM server_status_events`) != 0 {
		t.Error("a late heartbeat brought the server online")
	}
	if e.count(`SELECT count(*) FROM services WHERE status = 'missing'`) != 0 {
		t.Error("a late sync changed the services")
	}
	if e.count(`SELECT count(*) FROM metric_samples`) != 0 {
		t.Error("a late sample was stored")
	}
}

func TestAgentChangesRollBackWithoutAudit(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	paired, unpaired := e.createServer(owner, "Bir"), e.createServer(owner, "İki")
	key := e.pairedAgent(owner, paired)
	e.heartbeat(key).want(200)
	p := e.startPairing()
	e.exec(`ALTER TABLE audit_logs ADD CONSTRAINT block_writes CHECK (false) NOT VALID`)

	e.revoke(owner, paired).wantError(500, "internal")
	e.pair(owner, unpaired, p.code).wantError(500, "internal")
	e.heartbeat(key).want(200)
	if v := e.serverJSON(owner, paired); v["status"] != "online" || len(e.statusEvents(paired)) != 1 {
		t.Errorf("unrecorded revocation was committed: %v", v)
	}
	if n := e.count(`SELECT count(*) FROM agents WHERE server_id = $1 OR paired_at IS NULL AND pairing_code_hash IS NOT NULL`, unpaired); n != 1 {
		t.Error("unrecorded pairing was committed")
	}
}
