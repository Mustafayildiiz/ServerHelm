package handler_test

import (
	"context"
	"net/url"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"
)

// reported is one entry of an agent's service list.
func reported(ref, status string) obj {
	return obj{"external_ref": ref, "name": ref, "kind": "container", "image": "image", "mem_limit_bytes": nil, "status": status}
}

func (e *env) sync(key string, services ...any) response {
	e.t.Helper()
	return e.do("PUT", "/agent/v1/services", key, obj{"services": list(services...)})
}

func (e *env) serviceJSON(by session, serviceID string) obj {
	e.t.Helper()
	return e.do("GET", "/api/v1/services/"+serviceID, by.access, nil).want(200).json()
}

// listServices returns the service list a member sees.
func (e *env) listServices(by session, serverID string, query url.Values) []any {
	e.t.Helper()
	items, _ := e.do("GET", "/api/v1/servers/"+serverID+"/services?"+query.Encode(), by.access, nil).want(200).json()["items"].([]any)
	return items
}

func (e *env) serviceID(serverID, ref string) string {
	e.t.Helper()
	var id string
	e.query(&id, `SELECT id FROM services WHERE server_id = $1 AND external_ref = $2`, serverID, ref)
	return id
}

type serviceEvent struct {
	From, To string // From is empty for a new service
	At       time.Time
}

func (e *env) wantServiceEvents(serviceID string, want ...serviceEvent) {
	e.t.Helper()
	rows, err := e.pool.Query(context.Background(), `
		SELECT coalesce(from_status, ''), to_status, occurred_at FROM service_events WHERE service_id = $1 ORDER BY occurred_at`, serviceID)
	if err != nil {
		e.t.Fatal(err)
	}
	defer rows.Close()
	var got []serviceEvent
	for rows.Next() {
		var ev serviceEvent
		if err := rows.Scan(&ev.From, &ev.To, &ev.At); err != nil {
			e.t.Fatal(err)
		}
		ev.At = ev.At.UTC()
		got = append(got, ev)
	}
	if err := rows.Err(); err != nil {
		e.t.Fatal(err)
	}
	if !reflect.DeepEqual(got, want) {
		e.t.Fatalf("service events = %v, want %v", got, want)
	}
}

func TestServiceSync(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)
	key, otherKey := e.pairedAgent(owner, id), e.pairedAgent(owner, other)
	e.sync(otherKey, reported("minecraft", "running")).want(204)
	otherService := e.serviceID(other, "minecraft")
	untouched := e.serviceJSON(owner, otherService)

	first := e.clk.Now()
	minecraft := obj{
		"external_ref": "mc-1", "name": "Minecraft", "kind": "game_server", "image": "itzg/minecraft-server",
		"mem_limit_bytes": 2147483648, "group_name": "oyun", "status": "running",
	}
	if r := e.sync(key, minecraft, reported("jellyfin", "stopped")).want(204); len(r.body) != 0 {
		t.Errorf("sync = %s", r.body)
	}
	mc, jellyfin := e.serviceID(id, "mc-1"), e.serviceID(id, "jellyfin")
	allActions := list("service.start", "service.stop", "service.restart", "logs.read")
	want := obj{
		"id": mc, "server_id": id, "name": "Minecraft", "kind": "game_server", "image": "itzg/minecraft-server",
		"mem_limit_bytes": 2147483648.0, "group_name": "oyun", "status": "running", "last_seen_at": "2026-01-31T12:00:00Z",
		"capabilities": allActions, "active_command": nil,
	}
	if got := e.serviceJSON(owner, mc); !reflect.DeepEqual(got, want) {
		t.Errorf("service =\n%v, want\n%v", got, want)
	}
	e.wantServiceEvents(mc, serviceEvent{"", "running", first})
	e.wantServiceEvents(jellyfin, serviceEvent{"", "stopped", first})
	e.setGrants(owner, id, operator.userID, grant(mc, "can_start", "can_logs")).want(200)

	// Only a changed state is an event, but every value follows the agent.
	e.clk.Advance(time.Minute)
	second := e.clk.Now()
	minecraft["name"], minecraft["image"], minecraft["mem_limit_bytes"] = "MC", "itzg/minecraft-server:2", nil
	// A container that left its Compose project loses the group.
	minecraft["group_name"], want["group_name"] = nil, nil
	e.sync(key, minecraft, reported("jellyfin", "running")).want(204)
	want["name"], want["image"], want["mem_limit_bytes"], want["last_seen_at"] = "MC", "itzg/minecraft-server:2", nil, "2026-01-31T12:01:00Z"
	if got := e.serviceJSON(owner, mc); !reflect.DeepEqual(got, want) {
		t.Errorf("service =\n%v, want\n%v", got, want)
	}
	e.wantServiceEvents(mc, serviceEvent{"", "running", first})
	e.wantServiceEvents(jellyfin, serviceEvent{"", "stopped", first}, serviceEvent{"stopped", "running", second})

	// A removed container is missing, once, and was last seen when it was there.
	e.clk.Advance(time.Minute)
	third := e.clk.Now()
	e.sync(key, reported("jellyfin", "running")).want(204)
	e.clk.Advance(time.Minute)
	e.sync(key, reported("jellyfin", "running")).want(204)
	want["status"] = "missing"
	if got := e.serviceJSON(owner, mc); !reflect.DeepEqual(got, want) {
		t.Errorf("missing service =\n%v, want\n%v", got, want)
	}
	if v := e.serverJSON(owner, id); v["service_count"] != 1.0 {
		t.Errorf("service_count = %v, want only the present one", v["service_count"])
	}
	e.wantServiceEvents(mc, serviceEvent{"", "running", first}, serviceEvent{"running", "missing", third})

	// It comes back as the same service with its permissions.
	e.clk.Advance(time.Minute)
	fourth := e.clk.Now()
	minecraft["status"] = "restarting"
	e.sync(key, reported("jellyfin", "running"), minecraft).want(204)
	want["status"], want["last_seen_at"], want["capabilities"] = "restarting", "2026-01-31T12:04:00Z", list("service.start", "logs.read")
	if got := e.serviceJSON(operator, mc); !reflect.DeepEqual(got, want) {
		t.Errorf("returned service =\n%v, want\n%v", got, want)
	}
	e.wantServiceEvents(mc, serviceEvent{"", "running", first}, serviceEvent{"running", "missing", third}, serviceEvent{"missing", "restarting", fourth})

	// Docker answered and there is no container left.
	e.sync(key).want(204)
	if n := e.count(`SELECT count(*) FROM services WHERE server_id = $1 AND status = 'missing'`, id); n != 2 {
		t.Errorf("%d services are missing after an empty list, want 2", n)
	}
	if got := e.serviceJSON(owner, otherService); !reflect.DeepEqual(got, untouched) {
		t.Errorf("another server's service changed: %v", got)
	}
	e.wantServiceEvents(otherService, serviceEvent{"", "running", first})
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE action LIKE 'service.%'`); n != 0 {
		t.Error("a sync was audited")
	}
}

func TestServiceSyncInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	e.sync(key, reported("minecraft", "running")).want(204)
	before := e.listServices(owner, id, nil)

	with := func(name string, value any) obj {
		s := reported("new", "running")
		s[name] = value
		return s
	}
	for name, services := range map[string]any{
		"no list":            nil,
		"no reference":       list(with("external_ref", "")),
		"NUL in a reference": list(with("external_ref", "a\x00b")),
		"same service twice": list(reported("new", "running"), reported("new", "stopped")),
		"unknown kind":       list(with("kind", "vm")),
		"unknown status":     list(with("status", "paused")),
		"missing status":     list(with("status", "missing")),
		"negative limit":     list(with("mem_limit_bytes", -1)),
		"one bad of two":     list(reported("good", "running"), with("status", "")),
	} {
		t.Run(name, func(t *testing.T) {
			r := e.do("PUT", "/agent/v1/services", key, obj{"services": services})
			r.t = t
			r.wantField("services")
		})
	}
	e.do("PUT", "/agent/v1/services", key, obj{}).wantField("services")
	for _, body := range []any{nil, "text", obj{"services": "all"}, obj{"services": list(obj{"mem_limit_bytes": "1g"})}} {
		e.do("PUT", "/agent/v1/services", key, body).wantError(400, "bad_request")
	}
	if got := e.listServices(owner, id, nil); !reflect.DeepEqual(got, before) {
		t.Errorf("a rejected list changed the services: %v", got)
	}

	// Labels are free text, so odd ones are cleaned.
	e.sync(key,
		obj{"external_ref": "long", "name": "\x00" + strings.Repeat("ş", 300), "kind": "container", "image": "a\x00b", "status": "running"},
		obj{"external_ref": "unnamed", "name": "\x00", "kind": "container", "status": "running"},
	).want(204)
	if v := e.serviceJSON(owner, e.serviceID(id, "long")); v["name"] != strings.Repeat("ş", 200) || v["image"] != "ab" {
		t.Errorf("service = %v", v)
	}
	if v := e.serviceJSON(owner, e.serviceID(id, "unnamed")); v["name"] != "unnamed" || v["image"] != "" {
		t.Errorf("service = %v", v)
	}
}

func TestConcurrentServiceSyncs(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	send := func() response {
		return e.doFrom("192.0.2.52", "PUT", "/agent/v1/services", key, obj{"services": list(reported("minecraft", "running"))})
	}
	for _, r := range e.race(id, send, send) {
		r.want(204)
	}
	e.wantServiceEvents(e.serviceID(id, "minecraft"), serviceEvent{"", "running", e.clk.Now()})
}

func TestListServices(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	game := reported("minecraft", "running")
	game["kind"] = "game_server"
	gone := reported("eski", "running")
	e.sync(key, game, reported("IŞIK Medya", "stopped"), reported("jellyfin", "running"), gone).want(204)
	e.sync(key, game, reported("IŞIK Medya", "stopped"), reported("jellyfin", "running")).want(204)
	e.service(e.createServer(owner, "Diğer"), "minecraft", "running")

	for query, want := range map[string][]string{
		"":                              {"IŞIK Medya", "eski", "jellyfin", "minecraft"},
		"q=ışık":                        {"IŞIK Medya"},
		"q=%20MEDYA%20":                 {"IŞIK Medya"},
		"q=%25":                         nil,
		"status=running":                {"jellyfin", "minecraft"},
		"status=missing":                {"eski"},
		"kind=game_server":              {"minecraft"},
		"kind=container&status=stopped": {"IŞIK Medya"},
		"q=jelly&status=stopped":        nil,
	} {
		values, err := url.ParseQuery(query)
		if err != nil {
			t.Fatal(err)
		}
		var got []string
		for _, item := range e.listServices(owner, id, values) {
			got = append(got, item.(obj)["name"].(string))
		}
		slices.Sort(got)
		if !reflect.DeepEqual(got, want) {
			t.Errorf("%q = %v, want %v", query, got, want)
		}
	}
	if items := e.listServices(owner, id, nil); !reflect.DeepEqual(items[1], e.serviceJSON(owner, items[1].(obj)["id"].(string))) {
		t.Errorf("list and single service differ: %v", items[1])
	}
	for _, query := range []string{"status=broken", "kind=vm", "q=a%00b"} {
		e.do("GET", "/api/v1/servers/"+id+"/services?"+query, owner.access, nil).wantError(400, "bad_request")
	}
	e.do("GET", "/api/v1/servers/nope/services", owner.access, nil).wantError(400, "bad_request")
	e.do("GET", "/api/v1/services/nope", owner.access, nil).wantError(400, "bad_request")
}

func TestServiceCapabilitiesAndActiveCommand(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft, jellyfin := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "running")
	users := map[string]session{"owner": owner}
	for _, role := range []string{"admin", "operator", "viewer"} {
		users[role] = e.registerVerified(role + "@serverhelm.test")
		e.addMember(id, users[role], role)
	}
	e.setGrants(owner, id, users["operator"].userID, grant(minecraft, "can_restart", "can_logs")).want(200)
	all := list("service.start", "service.stop", "service.restart", "logs.read")
	for role, want := range map[string][2][]any{ // minecraft, jellyfin
		"owner": {all, all}, "admin": {all, all}, "operator": {list("service.restart", "logs.read"), list()}, "viewer": {list(), list()},
	} {
		items := e.listServices(users[role], id, nil)
		got := [2]any{items[1].(obj)["capabilities"], items[0].(obj)["capabilities"]}
		if !reflect.DeepEqual(got, [2]any{want[0], want[1]}) {
			t.Errorf("capabilities as %s = %v, want %v", role, got, want)
		}
	}

	// Finished commands and log requests are not active.
	e.storedCommand(owner, id, minecraft, "stop", "succeeded")
	e.storedCommand(owner, id, minecraft, "logs_tail", "queued")
	if v := e.serviceJSON(owner, minecraft); v["active_command"] != nil {
		t.Errorf("active_command = %v, want none", v["active_command"])
	}
	for _, status := range []string{"queued", "sent", "acked"} {
		serviceID := e.service(id, "svc-"+status, "running")
		want := obj{"id": e.storedCommand(owner, id, serviceID, "restart", status), "action": "restart", "status": status}
		if v := e.serviceJSON(users["viewer"], serviceID); !reflect.DeepEqual(v["active_command"], want) {
			t.Errorf("active_command = %v, want %v", v["active_command"], want)
		}
	}
	if v := e.serviceJSON(owner, jellyfin); v["active_command"] != nil {
		t.Errorf("active_command of another service = %v", v["active_command"])
	}
}

// TestStopExpected goes through every rule of docs/moduller/komut-kuyrugu.md for the
// flag that keeps a wanted stop from raising an alert.
func TestStopExpected(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)

	// Each step is a state the agent reports, or a command that the agent takes and
	// answers with an outcome: "" leaves it acknowledged, "timeout" lets the time for the
	// result run out, and "expired" lets it run out before the agent acknowledges.
	type step struct {
		state, action, outcome string
	}
	state := func(s string) step { return step{state: s} }
	stop, stopped := step{action: "stop"}, step{action: "stop", outcome: "succeeded"}
	lost, expired := step{action: "stop", outcome: "timeout"}, step{action: "stop", outcome: "expired"}
	for name, c := range map[string]struct {
		before bool // the flag before the steps
		steps  []step
		want   bool
	}{
		"stop acknowledged":                   {false, []step{state("running"), stop}, true},
		"stop succeeded":                      {false, []step{state("running"), stopped, state("stopped")}, true},
		"stop failed":                         {false, []step{state("running"), {action: "stop", outcome: "failed"}}, false},
		"start acknowledged":                  {true, []step{state("stopped"), {action: "start"}}, true},
		"start succeeded":                     {true, []step{state("stopped"), {action: "start", outcome: "succeeded"}}, false},
		"start failed":                        {true, []step{state("stopped"), {action: "start", outcome: "failed"}}, true},
		"start timed out":                     {true, []step{state("stopped"), {action: "start", outcome: "timeout"}, state("stopped")}, true},
		"start timed out but worked":          {true, []step{state("stopped"), {action: "start", outcome: "timeout"}, state("running")}, false},
		"restart acknowledged":                {true, []step{state("stopped"), {action: "restart"}}, true},
		"restart succeeded":                   {true, []step{state("stopped"), {action: "restart", outcome: "succeeded"}}, false},
		"restart failed":                      {true, []step{state("stopped"), {action: "restart", outcome: "failed"}}, true},
		"restart timed out":                   {true, []step{state("stopped"), {action: "restart", outcome: "timeout"}, state("stopped")}, true},
		"restart of a running service failed": {false, []step{state("running"), {action: "restart", outcome: "failed"}}, false},
		"stop timed out":                      {false, []step{state("running"), lost}, true},
		"stop timed out, still running":       {false, []step{state("running"), lost, state("running")}, false},
		"stop timed out, still unhealthy":     {false, []step{state("running"), lost, state("unhealthy")}, false},
		"stop timed out, stopped":             {false, []step{state("running"), lost, state("stopped")}, true},
		"stop timed out, then removed":        {false, []step{state("running"), lost, state("missing")}, true},
		"stop and restart timed out, running": {false, []step{state("running"), lost, {action: "restart", outcome: "timeout"}, state("running")}, false},
		"stop timed out, logs read since":     {false, []step{state("running"), lost, {action: "logs_tail", outcome: "succeeded"}, state("running")}, false},
		"stop timed out, next one rejected":   {false, []step{state("running"), lost, {action: "stop", outcome: "rejected"}, state("running")}, false},
		"stop timed out, next one runs":       {false, []step{state("running"), lost, stop, state("running")}, true},
		"stop timed out, next one succeeded":  {false, []step{state("running"), lost, stopped, state("running")}, true},
		"stop expired, still running":         {false, []step{state("running"), stopped, expired, state("running")}, false},
		"stop expired before a wanted stop":   {false, []step{state("running"), expired, stopped, state("running")}, true},
		"logs read":                           {true, []step{state("stopped"), {action: "logs_tail", outcome: "failed"}}, true},
		"started by hand":                     {true, []step{state("stopped"), state("running")}, false},
		"started by hand but unhealthy":       {true, []step{state("stopped"), state("unhealthy")}, false},
		"back after it was removed":           {true, []step{state("missing"), state("running")}, false},
		"back but stopped":                    {true, []step{state("missing"), state("stopped")}, true},
		"still running while shutting down":   {false, []step{state("running"), stop, state("running")}, true},
		"still unhealthy while shutting down": {false, []step{state("unhealthy"), stop, state("running")}, true},
		"reported late after the stop":        {false, []step{state("running"), stopped, state("running"), state("stopped")}, true},
		"crash loop while shutting down":      {false, []step{state("restarting"), stop, state("running"), state("stopped")}, true},
		"started by hand after the stop":      {false, []step{state("running"), stopped, state("stopped"), state("running")}, false},
		"crash without a command":             {false, []step{state("running"), state("stopped")}, false},
	} {
		t.Run(name, func(t *testing.T) {
			service := e.service(id, name, c.steps[0].state)
			e.exec(`UPDATE services SET stop_expected = $1 WHERE id = $2`, c.before, service)
			for _, s := range c.steps[1:] {
				if s.state == "missing" {
					e.sync(key).want(204)
					continue
				}
				if s.state != "" {
					e.sync(key, reported(name, s.state)).want(204)
					continue
				}
				e.clk.Advance(time.Second) // commands of a service follow each other
				command := e.storedCommand(owner, id, service, s.action, "sent")
				if s.outcome != "expired" && s.outcome != "rejected" {
					e.ack(key, command).want(204)
				}
				switch s.outcome {
				case "":
				case "timeout", "expired":
					e.clk.Advance(5 * time.Minute)
					e.timeOut()
					if got := e.commandStatus(command); got != "timeout" {
						t.Fatalf("the command is %s, want timeout", got)
					}
				default:
					e.finish(key, command, obj{"outcome": s.outcome}).want(204)
				}
			}
			var got bool
			if e.query(&got, `SELECT stop_expected FROM services WHERE id = $1`, service); got != c.want {
				t.Errorf("stop_expected = %v, want %v", got, c.want)
			}
		})
	}

	// A rejected stop was never carried out.
	service := e.service(id, "rejected", "running")
	e.finish(key, e.storedCommand(owner, id, service, "stop", "sent"), obj{"outcome": "rejected"}).want(204)
	if e.count(`SELECT count(*) FROM services WHERE id = $1 AND stop_expected`, service) != 0 {
		t.Error("a rejected stop sets stop_expected")
	}

	// The lost stop of one service says nothing about another one.
	shutting := e.service(id, "shutting-down", "running")
	e.ack(key, e.storedCommand(owner, id, shutting, "stop", "sent")).want(204)
	e.clk.Advance(time.Second)
	e.storedCommand(owner, id, e.service(id, "neighbour", "running"), "stop", "timeout")
	e.sync(key, reported("shutting-down", "running"), reported("neighbour", "running")).want(204)
	if e.count(`SELECT count(*) FROM services WHERE id = $1 AND stop_expected`, shutting) != 1 {
		t.Error("the lost stop of another service cleared stop_expected")
	}
}
