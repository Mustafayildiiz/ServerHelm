package handler_test

import (
	"context"
	"fmt"
	"maps"
	"net/url"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
)

// storedCommand adds a command without the API and returns its id.
func (e *env) storedCommand(by session, serverID, serviceID, action, status string) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO commands (id, server_id, service_id, requested_by, action, status, idempotency_key, created_at, acked_at, expires_at)
		VALUES ($1, $2, $3, $4, $5, $6, gen_random_uuid(), $7, CASE WHEN $6 = 'acked' THEN $7::timestamptz END, $8)`,
		id, serverID, serviceID, by.userID, action, status, e.clk.Now(), e.clk.Now().Add(5*time.Minute))
	return id
}

func (e *env) ack(key, commandID string) response {
	e.t.Helper()
	return e.do("POST", "/agent/v1/commands/"+commandID+"/ack", key, nil)
}

func (e *env) finish(key, commandID string, result obj) response {
	e.t.Helper()
	return e.do("POST", "/agent/v1/commands/"+commandID+"/result", key, result)
}

// command asks a service to do something, with a new idempotency key.
func (e *env) command(by session, serviceID, action string) response {
	e.t.Helper()
	return e.do("POST", commandPath(serviceID, action), by.access, commandBody(action, uuid.NewString()))
}

// commandPath returns the route for an action. Reading logs has its own.
func commandPath(serviceID, action string) string {
	if action == "logs_tail" {
		return "/api/v1/services/" + serviceID + "/logs"
	}
	return "/api/v1/services/" + serviceID + "/commands"
}

func commandBody(action, key string) obj {
	if action == "logs_tail" {
		return obj{"idempotency_key": key}
	}
	return obj{"action": action, "idempotency_key": key}
}

// poll asks for commands in the background.
func (e *env) poll(ctx context.Context, key string) <-chan response {
	answer := make(chan response, 1)
	go func() { answer <- e.doContext(ctx, "192.0.2.53", "GET", "/agent/v1/commands/poll", key, nil) }()
	return answer
}

// delivered returns the ids of the commands in the answer to a poll.
func (r response) delivered() []string {
	r.t.Helper()
	commands, ok := r.want(200).json()["commands"].([]any)
	if !ok {
		r.t.Fatalf("no list of commands: %s", r.body)
	}
	ids := []string{}
	for _, c := range commands {
		ids = append(ids, c.(obj)["id"].(string))
	}
	return ids
}

// fetch polls when commands are waiting.
func (e *env) fetch(key string) []string {
	e.t.Helper()
	return e.answer(e.poll(context.Background(), key)).delivered()
}

// wantNothingToFetch proves that a poll finds nothing and starts to wait, besides the
// given number of other polls.
func (e *env) wantNothingToFetch(key string, others int) {
	e.t.Helper()
	ctx, hangUp := context.WithCancel(context.Background())
	defer hangUp()
	poll := e.poll(ctx, key)
	e.awaitPolls(others + 1)
	hangUp()
	if ids := e.answer(poll).delivered(); len(ids) != 0 {
		e.t.Fatalf("commands %v were delivered, want none", ids)
	}
	e.awaitPolls(others)
}

func (e *env) commandJSON(by session, id string) obj {
	e.t.Helper()
	return e.do("GET", "/api/v1/commands/"+id, by.access, nil).want(200).json()
}

func (e *env) commandStatus(id string) string {
	e.t.Helper()
	var status string
	e.query(&status, `SELECT status FROM commands WHERE id = $1`, id)
	return status
}

func (e *env) timeOut() {
	e.t.Helper()
	if err := e.commands.TimeoutOverdue(context.Background()); err != nil {
		e.t.Fatal(err)
	}
}

// commandAudit is the expected audit record of a command.
func commandAudit(action, result string, by session, serverID, serviceID, name string, at time.Time, metadata obj) auditRow {
	metadata["service_name"] = name
	return auditRow{
		Actor: &by.userID, Server: &serverID, Target: &serviceID, Action: action, Result: result, Type: "service",
		Metadata: metadata, CreatedAt: at,
	}
}

func TestCommandLifecycle(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		action, status string
		args           obj
		result         obj // what the agent reports
		want           obj // Command.result
	}{
		"start":   {"start", "succeeded", obj{}, obj{"outcome": "succeeded"}, obj{"success": true, "message": nil, "output": nil}},
		"stop":    {"stop", "succeeded", obj{}, obj{"outcome": "succeeded", "message": ""}, obj{"success": true, "message": nil, "output": nil}},
		"restart": {"restart", "failed", obj{}, obj{"outcome": "failed", "message": "Port 25565 dolu", "output": nil}, obj{"success": false, "message": "Port 25565 dolu", "output": nil}},
		"logs": {"logs_tail", "succeeded", obj{"lines": 200.0}, obj{"outcome": "succeeded", "output": "satır 1\nsatır 2\n"},
			obj{"success": true, "message": nil, "output": "satır 1\nsatır 2\n"}},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			e := newEnv(t)
			owner := e.registerVerified("a@serverhelm.test")
			id := e.createServer(owner, "Ev")
			key := e.pairedAgent(owner, id)
			e.sync(key, obj{"external_ref": "mc-1", "name": "minecraft", "kind": "container", "image": "image", "status": "running"}).want(204)
			minecraft := e.serviceID(id, "mc-1")

			createdAt := e.clk.Now()
			r := e.doFrom("192.0.2.9", "POST", commandPath(minecraft, c.action), owner.access, commandBody(c.action, uuid.NewString())).want(202)
			command := r.json()
			commandID, _ := command["id"].(string)
			want := obj{
				"id": commandID, "server_id": id, "service_id": minecraft, "service_name": "minecraft", "action": c.action, "args": c.args,
				"status": "queued", "requested_by": obj{"id": owner.userID, "display_name": "Ahmet"},
				"created_at": "2026-01-31T12:00:00Z", "sent_at": nil, "acked_at": nil, "finished_at": nil,
				"expires_at": "2026-01-31T12:05:00Z", "result": nil,
			}
			check := func() {
				t.Helper()
				if got := e.commandJSON(owner, commandID); !reflect.DeepEqual(got, want) {
					t.Errorf("command =\n%v, want\n%v", got, want)
				}
			}
			if !reflect.DeepEqual(command, want) {
				t.Errorf("created command =\n%v, want\n%v", command, want)
			}
			check()

			e.clk.Advance(time.Second)
			sent := e.answer(e.poll(context.Background(), key)).want(200).json()
			if w := (obj{"commands": list(obj{
				"id": commandID, "action": c.action, "external_ref": "mc-1", "args": c.args, "expires_at": "2026-01-31T12:05:00Z",
			})}); !reflect.DeepEqual(sent, w) {
				t.Errorf("poll =\n%v, want\n%v", sent, w)
			}
			want["status"], want["sent_at"] = "sent", "2026-01-31T12:00:01Z"
			check()

			e.clk.Advance(time.Second)
			if r := e.ack(key, commandID).want(204); len(r.body) != 0 {
				t.Errorf("ack = %s", r.body)
			}
			want["status"], want["acked_at"] = "acked", "2026-01-31T12:00:02Z"
			check()

			e.clk.Advance(time.Second)
			if r := e.finish(key, commandID, c.result).want(204); len(r.body) != 0 {
				t.Errorf("result = %s", r.body)
			}
			want["status"], want["finished_at"], want["result"] = c.status, "2026-01-31T12:00:03Z", c.want
			check()

			created := commandAudit("command.created", "success", owner, id, minecraft, "minecraft", createdAt, obj{"action": c.action, "command_id": commandID})
			created.IP = "192.0.2.9"
			result := "success"
			if c.status != "succeeded" {
				result = "failed"
			}
			finished := commandAudit("command.finished", result, owner, id, minecraft, "minecraft", e.clk.Now(),
				obj{"action": c.action, "command_id": commandID, "status": c.status})
			if rows := e.auditRows("action LIKE 'command.%'"); !reflect.DeepEqual(rows, []auditRow{created, finished}) {
				t.Errorf("audit = %+v", rows)
			}
		})
	}
}

// TestCommandTransitions tries every request and the timeout job in every state.
func TestCommandTransitions(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)

	states := []string{"queued", "sent", "acked", "succeeded", "failed", "rejected", "timeout"}
	// What each request makes of a state. It is refused in all others.
	for request, next := range map[string]map[string]string{
		"ack":       {"sent": "acked", "acked": "acked"},
		"succeeded": {"acked": "succeeded"},
		"failed":    {"acked": "failed"},
		"rejected":  {"sent": "rejected"},
	} {
		for _, state := range states {
			command := e.storedCommand(owner, id, e.service(id, uuid.NewString(), "running"), "restart", state)
			var r response
			if request == "ack" {
				r = e.ack(key, command)
			} else {
				r = e.finish(key, command, obj{"outcome": request})
			}
			want, allowed := next[state]
			if allowed {
				r.want(204)
			} else {
				want = state
				r.wantError(409, "command_finished")
			}
			if got := e.commandStatus(command); got != want {
				t.Errorf("%s in state %s = %s, want %s", request, state, got, want)
			}
			results := 0
			if allowed && request != "ack" {
				results = 1
			}
			if n := e.count(`SELECT count(*) FROM command_results WHERE command_id = $1`, command); n != results {
				t.Errorf("%s in state %s stored %d results, want %d", request, state, n, results)
			}
			if n := e.count(`SELECT count(*) FROM audit_logs WHERE metadata->>'command_id' = $1`, command); n != results {
				t.Errorf("%s in state %s wrote %d audit records, want %d", request, state, n, results)
			}
		}
	}

	// Only a queued command is delivered, and only an unfinished one runs out of time.
	other := e.createServer(owner, "Diğer")
	otherKey := e.pairedAgent(owner, other)
	commands := map[string]string{}
	for _, state := range states {
		commands[state] = e.storedCommand(owner, other, e.service(other, state, "running"), "restart", state)
	}
	if got := e.fetch(otherKey); !reflect.DeepEqual(got, []string{commands["queued"]}) {
		t.Errorf("delivered = %v, want only the queued command", got)
	}
	commands["newer"] = e.storedCommand(owner, other, e.service(other, "newer", "running"), "restart", "queued")
	e.clk.Advance(time.Hour)
	e.timeOut()
	for state, command := range commands {
		want := state
		if slices.Contains([]string{"queued", "newer", "sent", "acked"}, state) {
			want = "timeout"
		}
		if got := e.commandStatus(command); got != want {
			t.Errorf("%s command after an hour = %s, want %s", state, got, want)
		}
	}
}

func TestCommandTimeouts(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	minecraft := e.service(id, "minecraft", "running")

	wantTimeout := func(command, action string, finishedAt time.Time) {
		t.Helper()
		owner = e.refresh(owner.refresh).session(200) // the test takes longer than an access token
		v := e.commandJSON(owner, command)
		if v["status"] != "timeout" || v["finished_at"] != finishedAt.Format(time.RFC3339Nano) || v["result"] != nil {
			t.Errorf("command = %v, want a timeout at %v", v, finishedAt)
		}
		want := []auditRow{commandAudit("command.finished", "failed", owner, id, minecraft, "minecraft", finishedAt,
			obj{"action": action, "command_id": command, "status": "timeout"})}
		if rows := e.auditRows("action = 'command.finished' AND metadata->>'command_id' = $1", command); !reflect.DeepEqual(rows, want) {
			t.Errorf("audit = %+v, want %+v", rows, want)
		}
	}

	// queued: no agent asked for 5 minutes.
	command, _ := e.command(owner, minecraft, "start").want(202).json()["id"].(string)
	e.clk.Advance(5*time.Minute - time.Millisecond)
	e.timeOut()
	if got := e.commandStatus(command); got != "queued" {
		t.Errorf("status before the limit = %s", got)
	}
	e.clk.Advance(time.Millisecond)
	// It is over at this moment, whether or not the job has run.
	e.wantNothingToFetch(key, 0)
	e.timeOut()
	wantTimeout(command, "start", e.clk.Now())
	e.timeOut() // no second record

	// sent: no acknowledgment. The time since the creation counts, not since the delivery.
	command, _ = e.command(owner, minecraft, "restart").want(202).json()["id"].(string)
	e.clk.Advance(4 * time.Minute)
	e.fetch(key)
	e.clk.Advance(time.Minute - time.Millisecond)
	e.timeOut()
	if got := e.commandStatus(command); got != "sent" {
		t.Errorf("status before the limit = %s", got)
	}
	e.clk.Advance(time.Millisecond)
	e.ack(key, command).wantError(409, "command_finished")
	if got := e.commandStatus(command); got != "sent" {
		t.Errorf("a late ack changed the status to %s", got)
	}
	e.timeOut()
	wantTimeout(command, "restart", e.clk.Now())
	e.ack(key, command).wantError(409, "command_finished")
	e.finish(key, command, obj{"outcome": "rejected"}).wantError(409, "command_finished")

	// acked: no result for 120 s, counted from the acknowledgment. An ack in the last
	// moment is in time.
	command, _ = e.command(owner, minecraft, "stop").want(202).json()["id"].(string)
	e.fetch(key)
	e.clk.Advance(5*time.Minute - time.Millisecond)
	e.ack(key, command).want(204)
	e.clk.Advance(120*time.Second - time.Millisecond)
	e.ack(key, command).want(204) // repeated, does not start the time again
	e.timeOut()
	if got := e.commandStatus(command); got != "acked" {
		t.Errorf("status before the limit = %s", got)
	}
	e.clk.Advance(time.Millisecond)
	e.timeOut()
	wantTimeout(command, "stop", e.clk.Now())
	e.ack(key, command).wantError(409, "command_finished")
	for _, outcome := range []string{"succeeded", "failed", "rejected"} {
		e.finish(key, command, obj{"outcome": outcome, "message": "geç"}).wantError(409, "command_finished")
	}
	wantTimeout(command, "stop", e.clk.Now())
	// The agent may well have stopped the container, so this stays a wanted stop.
	if e.count(`SELECT count(*) FROM services WHERE id = $1 AND stop_expected`, minecraft) != 1 {
		t.Error("a stop without a result cleared stop_expected")
	}

	// The service accepts commands again.
	e.command(owner, minecraft, "start").want(202)
}

// One server that cannot be processed does not hold up the others.
func TestTimeoutsOfOtherServersGoOn(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	ids := []string{e.createServer(owner, "Bir"), e.createServer(owner, "İki"), e.createServer(owner, "Üç")}
	var commands []string
	for _, id := range ids {
		commands = append(commands, e.storedCommand(owner, id, e.service(id, "minecraft", "running"), "start", "queued"))
	}
	e.exec(`ALTER TABLE audit_logs ADD CONSTRAINT block_writes CHECK (server_id <> '` + ids[1] + `') NOT VALID`)
	e.clk.Advance(5 * time.Minute)
	if err := e.commands.TimeoutOverdue(context.Background()); err == nil {
		t.Error("a failed server was not reported")
	}
	var got []string
	for _, command := range commands {
		got = append(got, e.commandStatus(command))
	}
	if want := []string{"timeout", "queued", "timeout"}; !reflect.DeepEqual(got, want) {
		t.Errorf("statuses = %v, want %v", got, want)
	}
}

// A result and the timeout job may meet. Exactly one of them ends the command.
func TestResultRacesWithTimeout(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	for _, resultFirst := range []bool{true, false} {
		command := e.storedCommand(owner, id, e.service(id, uuid.NewString(), "running"), "start", "acked")
		e.clk.Advance(2 * time.Minute)
		result := func() response {
			return e.doFrom("192.0.2.54", "POST", "/agent/v1/commands/"+command+"/result", key, obj{"outcome": "succeeded"})
		}
		job := func() response {
			e.timeOut()
			return response{t: t, status: 204}
		}
		var answer response
		want := "succeeded"
		if resultFirst {
			answer = e.race(id, result, job)[0]
			answer.want(204)
		} else {
			answer = e.race(id, job, result)[1]
			answer.wantError(409, "command_finished")
			want = "timeout"
		}
		if got := e.commandStatus(command); got != want {
			t.Errorf("status = %s, want %s", got, want)
		}
		if n := e.count(`SELECT count(*) FROM audit_logs WHERE metadata->>'command_id' = $1`, command); n != 1 {
			t.Errorf("%d audit records, want 1", n)
		}
	}
}

// TestCommandPermissions tries every action as every role, and as an operator with
// each single permission.
func TestCommandPermissions(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	outsider := e.registerVerified("b@serverhelm.test")
	member := e.registerVerified("c@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.addMember(id, member, "viewer")
	actions := []string{"start", "stop", "restart", "logs_tail"}

	type caller struct {
		role, flag string
		allowed    []string
	}
	callers := []caller{
		{role: "viewer"}, {role: "operator", allowed: actions}, {role: "admin", allowed: actions}, {role: "operator", flag: "none"},
		{role: "operator", flag: "can_start", allowed: actions[:1]}, {role: "operator", flag: "can_stop", allowed: actions[1:2]},
		{role: "operator", flag: "can_restart", allowed: actions[2:3]}, {role: "operator", flag: "can_logs", allowed: actions[3:]},
	}
	for _, c := range callers {
		for _, action := range actions {
			name := c.role + " " + c.flag + " " + action
			service := e.service(id, name, "running")
			e.do("PATCH", memberPath(id, member.userID), owner.access, obj{"role": c.role}).want(200)
			if c.flag != "" {
				// The permission for another service does not count.
				all := grant(e.service(id, name+" 2", "running"), "can_start", "can_stop", "can_restart", "can_logs")
				e.setGrants(owner, id, member.userID, grant(service, c.flag), all).want(200)
			}
			r := e.doFrom("192.0.2.10", "POST", commandPath(service, action), member.access, commandBody(action, uuid.NewString()))
			created, audit := 1, []auditRow{commandAudit("command.created", "success", member, id, service, name, e.clk.Now(), obj{"action": action})}
			if slices.Contains(c.allowed, action) {
				audit[0].Metadata["command_id"] = r.want(202).json()["id"]
			} else {
				r.wantError(403, "forbidden")
				created = 0
				audit[0].Action, audit[0].Result = "command.denied", "denied"
			}
			audit[0].IP = "192.0.2.10"
			if n := e.count(`SELECT count(*) FROM commands WHERE service_id = $1`, service); n != created {
				t.Errorf("%s: %d commands, want %d", name, n, created)
			}
			if rows := e.auditRows("action LIKE 'command.%' AND target_id = $1", service); !reflect.DeepEqual(rows, audit) {
				t.Errorf("%s: audit = %+v, want %+v", name, rows, audit)
			}
		}
	}

	// Somebody who is no member learns nothing and leaves no record.
	service := e.service(id, "minecraft", "running")
	for _, action := range actions {
		hidden := e.command(outsider, service, action).wantError(404, "not_found")
		if unknown := e.command(outsider, uuid.NewString(), action).wantError(404, "not_found"); !reflect.DeepEqual(hidden, unknown) {
			t.Errorf("%s tells a hidden service from a missing one: %v / %v", action, hidden, unknown)
		}
	}
	if e.count(`SELECT count(*) FROM audit_logs WHERE target_id = $1`, service)+e.count(`SELECT count(*) FROM commands WHERE service_id = $1`, service) != 0 {
		t.Error("the request of an outsider left something behind")
	}
}

// A member who loses the permission while the request waits for the lock gets
// nothing done.
func TestCommandPermissionIsCheckedUnderTheLock(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft := e.service(id, "minecraft", "running")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)
	e.setGrants(owner, id, operator.userID, grant(minecraft, "can_start")).want(200)
	start := func() response {
		return e.doFrom("192.0.2.60", "POST", commandPath(minecraft, "start"), operator.access, commandBody("start", uuid.NewString()))
	}

	answers := e.race(id, func() response {
		return e.doFrom("192.0.2.61", "PUT", memberPath(id, operator.userID)+"/service-permissions", owner.access, obj{"items": list()})
	}, start)
	answers[0].want(200)
	answers[1].wantError(403, "forbidden")
	denied := commandAudit("command.denied", "denied", operator, id, minecraft, "minecraft", e.clk.Now(), obj{"action": "start"})
	denied.IP = "192.0.2.60"
	if rows := e.auditRows("action LIKE 'command.%'"); !reflect.DeepEqual(rows, []auditRow{denied}) {
		t.Errorf("audit = %+v", rows)
	}

	e.setGrants(owner, id, operator.userID, grant(minecraft, "can_start")).want(200)
	answers = e.race(id, func() response {
		return e.doFrom("192.0.2.61", "DELETE", memberPath(id, operator.userID), owner.access, nil)
	}, start)
	answers[0].want(204)
	answers[1].wantError(404, "not_found")
	if e.count(`SELECT count(*) FROM commands`) != 0 || len(e.auditRows("action LIKE 'command.%'")) != 1 {
		t.Error("the request of a removed member left something behind")
	}
}

func TestCommandIdempotency(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	e.addMember(id, admin, "admin")
	key := e.pairedAgent(owner, id)
	minecraft, jellyfin, foreign := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "running"), e.service(other, "minecraft", "running")
	send := func(by session, serviceID, action, key string) response {
		return e.do("POST", commandPath(serviceID, action), by.access, commandBody(action, key))
	}
	logs := func(key string, lines any) response {
		return e.do("POST", commandPath(minecraft, "logs_tail"), owner.access, obj{"idempotency_key": key, "lines": lines})
	}

	// The same request again returns the same command in its current state, whatever
	// happened since.
	first := uuid.NewString()
	command := send(owner, minecraft, "stop", first).want(202).json()
	commandID, _ := command["id"].(string)
	if got := send(owner, minecraft, "stop", first).want(200).json(); !reflect.DeepEqual(got, command) {
		t.Errorf("repeated request =\n%v, want\n%v", got, command)
	}
	e.fetch(key)
	e.ack(key, commandID).want(204)
	e.finish(key, commandID, obj{"outcome": "succeeded"}).want(204)
	e.sync(key).want(204) // the service is missing now
	if got := send(owner, minecraft, "stop", first).want(200).json(); got["id"] != commandID || got["status"] != "succeeded" {
		t.Errorf("repeated request = %v", got)
	}
	e.wantNothingToFetch(key, 0)
	e.sync(key, reported("minecraft", "running"), reported("jellyfin", "running")).want(204)

	// Anything else with this key is a mistake.
	send(owner, minecraft, "start", first).wantError(409, "idempotency_conflict")
	send(owner, minecraft, "logs_tail", first).wantError(409, "idempotency_conflict")
	send(owner, jellyfin, "stop", first).wantError(409, "idempotency_conflict")
	send(owner, foreign, "stop", first).wantError(409, "idempotency_conflict")

	// The number of lines belongs to the request. Leaving it out means 200.
	second := uuid.NewString()
	want := logs(second, 200).want(202).json()["id"]
	if got := send(owner, minecraft, "logs_tail", second).want(200).json()["id"]; got != want {
		t.Errorf("repeated log request = %v, want %v", got, want)
	}
	logs(second, 100).wantError(409, "idempotency_conflict")

	// Keys of different users have nothing to do with each other.
	if got := send(admin, minecraft, "stop", first).want(202).json()["id"]; got == commandID {
		t.Error("a user got the command of another one")
	}

	// A repeated request needs the permission like the first one.
	e.do("PATCH", memberPath(id, admin.userID), owner.access, obj{"role": "viewer"}).want(200)
	send(admin, minecraft, "stop", first).wantError(403, "forbidden")

	if n := e.count(`SELECT count(*) FROM audit_logs WHERE action = 'command.created'`); n != 3 || e.count(`SELECT count(*) FROM commands`) != 3 {
		t.Errorf("%d commands were recorded, want 3", n)
	}
}

func TestCommandInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft, gone := e.service(id, "minecraft", "running"), e.service(id, "eski", "missing")
	newKey := uuid.NewString

	for _, action := range []any{"", "logs_tail", "exec", "START", nil} {
		e.do("POST", commandPath(minecraft, "start"), owner.access, obj{"action": action, "idempotency_key": newKey()}).wantField("action")
	}
	for _, lines := range []int{0, -1, 501} {
		e.do("POST", commandPath(minecraft, "logs_tail"), owner.access, obj{"lines": lines, "idempotency_key": newKey()}).wantField("lines")
	}
	for _, lines := range []int{1, 500} {
		v := e.do("POST", commandPath(minecraft, "logs_tail"), owner.access, obj{"lines": lines, "idempotency_key": newKey()}).want(202).json()
		if !reflect.DeepEqual(v["args"], obj{"lines": float64(lines)}) {
			t.Errorf("args = %v, want %d lines", v["args"], lines)
		}
	}
	for _, action := range []string{"start", "logs_tail"} {
		path := commandPath(minecraft, action)
		e.do("POST", path, owner.access, obj{"action": action}).wantField("idempotency_key")
		e.do("POST", path, owner.access, commandBody(action, uuid.Nil.String())).wantField("idempotency_key")
		for _, body := range []any{nil, "text", commandBody(action, "nope"), obj{"action": 1, "lines": "all", "idempotency_key": newKey()}} {
			e.do("POST", path, owner.access, body).wantError(400, "bad_request")
		}
		e.do("POST", commandPath("nope", action), owner.access, commandBody(action, newKey())).wantError(400, "bad_request")
		e.command(owner, gone, action).wantError(409, "service_missing")
	}
	e.do("GET", "/api/v1/commands/nope", owner.access, nil).wantError(400, "bad_request")
	if n := e.count(`SELECT count(*) FROM commands`); n != 2 {
		t.Errorf("%d commands, want only the two valid ones", n)
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE action = 'command.denied'`); n != 0 {
		t.Error("an invalid request was recorded as denied")
	}
}

func TestOneActiveCommandPerService(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft := e.service(id, "minecraft", "running")
	send := func(serviceID, action, key string) func() response {
		return func() response {
			return e.doFrom("192.0.2.62", "POST", commandPath(serviceID, action), owner.access, commandBody(action, key))
		}
	}

	// Two commands at once: one wins, and the service keeps one active command.
	answers := e.race(id, send(minecraft, "restart", uuid.NewString()), send(minecraft, "stop", uuid.NewString()))
	answers[0].want(202)
	answers[1].wantError(409, "command_in_progress")
	command, _ := answers[0].json()["id"].(string)
	for _, status := range []string{"queued", "sent", "acked"} {
		e.exec(`UPDATE commands SET status = $1 WHERE id = $2`, status, command)
		for _, action := range []string{"start", "stop", "restart"} {
			e.command(owner, minecraft, action).wantError(409, "command_in_progress")
		}
	}
	// Logs can be read meanwhile, more than once, and other services are free.
	e.command(owner, minecraft, "logs_tail").want(202)
	e.command(owner, minecraft, "logs_tail").want(202)
	e.command(owner, e.service(id, "jellyfin", "running"), "stop").want(202)
	e.exec(`UPDATE commands SET status = 'succeeded' WHERE id = $1`, command)
	e.command(owner, minecraft, "stop").want(202)

	// The same request twice at once is one command.
	nextcloud, key := e.service(id, "nextcloud", "running"), uuid.NewString()
	answers = e.race(id, send(nextcloud, "start", key), send(nextcloud, "start", key))
	if first, second := answers[0].want(202).json(), answers[1].want(200).json(); first["id"] != second["id"] {
		t.Errorf("one request made two commands: %v / %v", first, second)
	}

	// The lock on one server does not cover another. The unique key does.
	other := e.createServer(owner, "Diğer")
	stolen, elsewhere := uuid.NewString(), e.service(other, "minecraft", "running")
	free := e.service(id, "free", "running")
	r := e.raceBehind(`
		INSERT INTO commands (server_id, service_id, requested_by, action, idempotency_key, expires_at)
		VALUES ($1, $2, $3, 'start', $4, now()) RETURNING pg_backend_pid()`,
		list(other, elsewhere, owner.userID, stolen), send(free, "start", stolen))
	r[0].wantError(409, "idempotency_conflict")
	if n := e.count(`SELECT count(*) FROM commands WHERE service_id = $1`, free); n != 0 {
		t.Error("a request with a used key made a command")
	}
}

// A service that disappears while the command waits for the lock takes no command.
func TestCommandRacesWithSync(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	minecraft := e.service(id, "minecraft", "running")
	answers := e.race(id, func() response {
		return e.doFrom("192.0.2.55", "PUT", "/agent/v1/services", key, obj{"services": list()})
	}, func() response {
		return e.doFrom("192.0.2.62", "POST", commandPath(minecraft, "start"), owner.access, commandBody("start", uuid.NewString()))
	})
	answers[0].want(204)
	answers[1].wantError(409, "service_missing")
}

func TestPollDeliversOnce(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	key, otherKey := e.pairedAgent(owner, id), e.pairedAgent(owner, other)

	expired := e.storedCommand(owner, id, e.service(id, "expired", "running"), "start", "queued")
	e.clk.Advance(5 * time.Minute)
	foreign := e.storedCommand(owner, other, e.service(other, "minecraft", "running"), "start", "queued")
	var queued []string
	for i := range 12 {
		e.clk.Advance(time.Second)
		queued = append(queued, e.storedCommand(owner, id, e.service(id, fmt.Sprint("svc-", i), "running"), "start", "queued"))
	}

	// The oldest come first, at most ten at a time.
	if got := e.fetch(key); !reflect.DeepEqual(got, queued[:10]) {
		t.Errorf("first poll = %v, want %v", got, queued[:10])
	}
	if got := e.fetch(key); !reflect.DeepEqual(got, queued[10:]) {
		t.Errorf("second poll = %v, want %v", got, queued[10:])
	}
	// If those answers got lost, the commands expire. They are never sent again.
	e.wantNothingToFetch(key, 0)
	if e.commandStatus(expired) != "queued" || e.commandStatus(foreign) != "queued" {
		t.Error("an expired command or one of another server was delivered")
	}
	if got := e.fetch(otherKey); !reflect.DeepEqual(got, []string{foreign}) {
		t.Errorf("poll of the other agent = %v", got)
	}
}

// Agents poll again when a connection breaks, so two polls can be open at once.
func TestConcurrentPolls(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	poll := func() response { return e.doFrom("192.0.2.53", "GET", "/agent/v1/commands/poll", key, nil) }
	var queued []string
	for i := range 12 {
		e.clk.Advance(time.Second)
		queued = append(queued, e.storedCommand(owner, id, e.service(id, fmt.Sprint("svc-", i), "running"), "start", "queued"))
	}

	// Both have asked already. Only the newer one can still be alive.
	answers := e.race(id, poll, poll)
	if older, newer := answers[0].delivered(), answers[1].delivered(); len(older) != 0 || !reflect.DeepEqual(newer, queued[:10]) {
		t.Errorf("older poll = %v, newer poll = %v, want all for the newer one", older, newer)
	}
	if got := e.fetch(key); !reflect.DeepEqual(got, queued[10:]) {
		t.Errorf("next poll = %v, want %v", got, queued[10:])
	}

	// Many at once, in any order: nothing is delivered twice or lost. There are more
	// commands than the older polls can take, so that the newest one finds some, too.
	pending := make(chan response, 6)
	for i := range 10 * cap(pending) {
		e.storedCommand(owner, id, e.service(id, fmt.Sprint("more-", i), "running"), "start", "queued")
	}
	for range cap(pending) {
		go func() { pending <- poll() }()
	}
	seen := map[string]bool{}
	for _, command := range queued {
		seen[command] = true
	}
	for range cap(pending) {
		for _, command := range e.answer(pending).delivered() {
			if seen[command] {
				t.Errorf("command %s was delivered twice", command)
			}
			seen[command] = true
		}
	}
	if n := e.count(`SELECT count(*) FROM commands WHERE status = 'sent'`); n != len(seen) {
		t.Errorf("%d commands are marked as sent, %d were delivered", n, len(seen))
	}
}

func TestPollWaits(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	key, otherKey := e.pairedAgent(owner, id), e.pairedAgent(owner, other)
	minecraft := e.service(id, "minecraft", "running")
	ctx := context.Background()

	// Nothing happens for 25 s.
	poll := e.poll(ctx, key)
	e.awaitPolls(1)
	e.clk.Advance(25*time.Second - time.Millisecond)
	e.awaitPolls(1)
	e.clk.Advance(time.Millisecond)
	if r := e.answer(poll).want(200); strings.TrimSpace(string(r.body)) != `{"commands":[]}` {
		t.Errorf("poll without news = %s", r.body)
	}

	// A new command reaches the waiting agent at once. The fake clock stands still, so
	// the agent does not get it by running into the end of its wait.
	poll = e.poll(ctx, key)
	bystander := e.poll(ctx, otherKey)
	e.awaitPolls(2)
	start := time.Now()
	command := e.command(owner, minecraft, "start").want(202).json()["id"]
	if got := e.answer(poll).delivered(); len(got) != 1 || got[0] != command {
		t.Errorf("waiting poll = %v, want %v", got, command)
	}
	if took := time.Since(start); took > 3*time.Second {
		t.Errorf("a new command took %v to reach the waiting agent, want at most 3 s", took)
	}
	e.awaitPolls(1) // the agent of the other server goes on waiting

	// A refused command does not reach the agent.
	e.command(owner, minecraft, "stop").wantError(409, "command_in_progress")
	e.wantNothingToFetch(key, 1)

	// A newer poll ends the older one at once and gets the next command.
	older := e.poll(ctx, key)
	e.awaitPolls(2)
	newer := e.poll(ctx, key)
	if got := e.answer(older).delivered(); len(got) != 0 {
		t.Errorf("older poll = %v", got)
	}
	e.awaitPolls(2)
	command = e.command(owner, minecraft, "logs_tail").want(202).json()["id"]
	if got := e.answer(newer).delivered(); len(got) != 1 || got[0] != command {
		t.Errorf("newer poll = %v, want %v", got, command)
	}

	// A shutdown does not wait for polls.
	e.polls.Close()
	if got := e.answer(bystander).delivered(); len(got) != 0 {
		t.Errorf("poll during a shutdown = %v", got)
	}
}

func TestEndOfTheAgentEndsItsPoll(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	for name, end := range map[string]func(id string){
		"revoked": func(id string) { e.revoke(owner, id).want(200) },
		"deleted": func(id string) { e.do("DELETE", "/api/v1/servers/"+id, owner.access, nil).want(204) },
	} {
		id := e.createServer(owner, "Ev")
		poll := e.poll(context.Background(), e.pairedAgent(owner, id))
		e.awaitPolls(1)
		end(id)
		r := e.answer(poll)
		if r.status != 401 {
			t.Errorf("%s: %d %s", name, r.status, r.body)
			continue
		}
		r.wantError(401, "agent_revoked")
	}
}

func TestAgentsOfOtherServers(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	otherKey := e.pairedAgent(owner, e.createServer(owner, "Diğer"))
	key := e.pairedAgent(owner, id)
	for _, status := range []string{"queued", "sent", "acked", "succeeded"} {
		command := e.storedCommand(owner, id, e.service(id, status, "running"), "stop", status)
		unknown := e.ack(key, uuid.NewString()).wantError(404, "not_found")
		if got := e.ack(otherKey, command).wantError(404, "not_found"); !reflect.DeepEqual(got, unknown) {
			t.Errorf("a foreign command can be told from an unknown one: %v", got)
		}
		for _, outcome := range []string{"succeeded", "failed", "rejected"} {
			e.finish(otherKey, command, obj{"outcome": outcome}).wantError(404, "not_found")
		}
		if got := e.commandStatus(command); got != status {
			t.Errorf("the agent of another server changed %s to %s", status, got)
		}
	}
	e.finish(key, uuid.NewString(), obj{"outcome": "failed"}).wantError(404, "not_found")
	if e.count(`SELECT count(*) FROM services WHERE stop_expected`)+e.count(`SELECT count(*) FROM command_results`) != 0 {
		t.Error("the agent of another server left something behind")
	}
}

func TestCommandResultInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	acked := func(action string) string {
		t.Helper()
		return e.storedCommand(owner, id, e.service(id, uuid.NewString(), "running"), action, "acked")
	}

	command := acked("start")
	for _, outcome := range []any{"", nil, "timeout", "acked", "ok"} {
		e.finish(key, command, obj{"outcome": outcome}).wantField("outcome")
	}
	for _, body := range []any{nil, "text", obj{"outcome": 1}, obj{"outcome": "succeeded", "output": list("a")}} {
		e.do("POST", "/agent/v1/commands/"+command+"/result", key, body).wantError(400, "bad_request")
	}
	e.ack(key, "nope").wantError(400, "bad_request")
	e.finish(key, "nope", obj{"outcome": "failed"}).wantError(400, "bad_request")
	if got := e.commandStatus(command); got != "acked" {
		t.Errorf("an invalid result changed the status to %s", got)
	}

	// Texts of the agent are cleaned. Only the end of a long log is kept, in whole
	// characters: the cut falls into the middle of a "ş".
	const limit = 64 << 10
	for name, c := range map[string]struct {
		action                  string
		message, output         any
		wantMessage, wantOutput any
	}{
		"nothing to say":      {"logs_tail", nil, nil, nil, nil},
		"empty log":           {"logs_tail", "", "", nil, ""},
		"NUL":                 {"logs_tail", "a\x00b", "c\x00d", "ab", "cd"},
		"long message":        {"stop", strings.Repeat("ş", 300), nil, strings.Repeat("ş", 200), nil},
		"longest log":         {"logs_tail", nil, strings.Repeat("x", limit), nil, strings.Repeat("x", limit)},
		"too long log":        {"logs_tail", nil, "first line\n" + strings.Repeat("x", limit), nil, strings.Repeat("x", limit)},
		"too long, multibyte": {"logs_tail", nil, strings.Repeat("ş", limit/2) + "x", nil, strings.Repeat("ş", limit/2-1) + "x"},
		"worst case escaping": {"logs_tail", nil, strings.Repeat("\x01", limit), nil, strings.Repeat("\x01", limit)},
		"output of a restart": {"restart", nil, "must not be stored", nil, nil},
	} {
		command := acked(c.action)
		e.finish(key, command, obj{"outcome": "succeeded", "message": c.message, "output": c.output}).want(204)
		want := obj{"success": true, "message": c.wantMessage, "output": c.wantOutput}
		if got := e.commandJSON(owner, command)["result"]; !reflect.DeepEqual(got, want) {
			t.Errorf("%s: result has another content than expected (%d bytes of output)", name, len(fmt.Sprint(got.(obj)["output"])))
		}
	}
}

// Logs may contain secrets. Only people who may read them at this moment get them,
// and they are nowhere else.
func TestLogOutputVisibility(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	minecraft, jellyfin := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "running")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)

	const secretLine = "test-secret-in-a-log"
	requestKey := uuid.NewString()
	request := func() response {
		return e.do("POST", commandPath(minecraft, "logs_tail"), operator.access, commandBody("logs_tail", requestKey))
	}
	e.setGrants(owner, id, operator.userID, grant(minecraft, "can_logs")).want(200)
	command, _ := request().want(202).json()["id"].(string)
	e.fetch(key)
	e.ack(key, command).want(204)
	e.finish(key, command, obj{"outcome": "succeeded", "message": secretLine + "-message", "output": secretLine}).want(204)

	outputs := func(by session) []any {
		t.Helper()
		items, _ := e.do("GET", "/api/v1/servers/"+id+"/commands", by.access, nil).want(200).json()["items"].([]any)
		if len(items) != 1 {
			t.Fatalf("commands = %v", items)
		}
		return list(e.commandJSON(by, command)["result"].(obj)["output"], items[0].(obj)["result"].(obj)["output"])
	}
	if got := append(outputs(operator), request().want(200).json()["result"].(obj)["output"]); !reflect.DeepEqual(got, list(secretLine, secretLine, secretLine)) {
		t.Errorf("output with the permission = %v", got)
	}
	// The permission is withdrawn, but not the one for another service.
	e.setGrants(owner, id, operator.userID, grant(minecraft, "can_stop"), grant(jellyfin, "can_logs")).want(200)
	if got := outputs(operator); !reflect.DeepEqual(got, list(nil, nil)) {
		t.Errorf("output without the permission = %v", got)
	}
	request().wantError(403, "forbidden")
	if got := outputs(owner); !reflect.DeepEqual(got, list(secretLine, secretLine)) {
		t.Errorf("output for the owner = %v", got)
	}
	e.do("DELETE", memberPath(id, operator.userID), owner.access, nil).want(204)
	e.do("GET", "/api/v1/commands/"+command, operator.access, nil).wantError(404, "not_found")

	var audited string
	e.query(&audited, `SELECT string_agg(metadata::text, ' ') FROM audit_logs`)
	if strings.Contains(e.logs.String(), secretLine) || strings.Contains(audited, secretLine) {
		t.Error("log output was logged or audited")
	}
}

func TestListCommands(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)
	minecraft, jellyfin := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "running")
	start := e.clk.Now()
	names := map[string]string{} // by id
	add := func(name string, by session, serverID, serviceID, status string) {
		names[e.storedCommand(by, serverID, serviceID, "logs_tail", status)] = name
	}
	add("a", owner, id, minecraft, "succeeded")
	add("b", operator, id, minecraft, "failed")
	e.clk.Advance(time.Hour)
	add("c", owner, id, jellyfin, "timeout")
	e.clk.Advance(time.Hour)
	add("d", operator, id, jellyfin, "queued")
	add("other server", operator, other, e.service(other, "minecraft", "running"), "queued")
	owner, operator = e.refresh(owner.refresh).session(200), e.refresh(operator.refresh).session(200)
	base := "/api/v1/servers/" + id + "/commands"

	// page returns the names on a page, newest first, and the cursor of the next one.
	page := func(by session, query url.Values) (string, string) {
		t.Helper()
		v := e.do("GET", base+"?"+query.Encode(), by.access, nil).want(200).json()
		got := ""
		for _, item := range v["items"].([]any) {
			got += names[item.(obj)["id"].(string)]
		}
		next, _ := v["next_cursor"].(string)
		return got, next
	}
	// a and b have the same time, so their ids decide.
	ab := "ab"
	ids := slices.Sorted(maps.Keys(names))
	if slices.IndexFunc(ids, func(id string) bool { return names[id] == "a" }) < slices.IndexFunc(ids, func(id string) bool { return names[id] == "b" }) {
		ab = "ba"
	}
	at := func(d time.Duration) string { return start.Add(d).Format(time.RFC3339) }
	for _, c := range []struct {
		by    session
		query url.Values
		want  string
	}{
		{owner, nil, "dc" + ab},
		{operator, nil, "db"}, // only their own
		{owner, url.Values{"service_id": {jellyfin}}, "dc"},
		{operator, url.Values{"service_id": {minecraft}}, "b"},
		{owner, url.Values{"service_id": {uuid.NewString()}}, ""},
		{owner, url.Values{"status": {"queued"}}, "d"},
		{owner, url.Values{"status": {"queued,timeout"}}, "dc"},
		{owner, url.Values{"from": {at(time.Hour)}}, "dc"},
		{owner, url.Values{"to": {at(time.Hour)}}, ab},
		{owner, url.Values{"from": {at(time.Hour)}, "to": {at(2 * time.Hour)}}, "c"},
		{owner, url.Values{"from": {"2026-01-31T16:00:00+03:00"}}, "dc"},
	} {
		if got, next := page(c.by, c.query); got != c.want || next != "" {
			t.Errorf("%v = %q (next %q), want %q", c.query, got, next, c.want)
		}
	}

	// Pages neither repeat nor skip anything, also between equal times.
	got, cursor := "", ""
	for range 4 {
		query := url.Values{"limit": {"1"}}
		if cursor != "" {
			query.Set("cursor", cursor)
		}
		var item string
		item, cursor = page(owner, query)
		got += item
	}
	if got != "dc"+ab || cursor != "" {
		t.Errorf("pages = %q (next %q)", got, cursor)
	}

	for _, query := range []string{"service_id=nope", "status=done", "status=queued,", "from=yesterday", "to=2026-01-31", "limit=0", "cursor=nope"} {
		e.do("GET", base+"?"+query, owner.access, nil).wantError(400, "bad_request")
	}
	e.do("GET", "/api/v1/servers/nope/commands", owner.access, nil).wantError(400, "bad_request")

	// The same rules for a single command. Those of others do not exist.
	for command, name := range names {
		r := e.do("GET", "/api/v1/commands/"+command, operator.access, nil)
		if name == "b" || name == "d" {
			r.want(200)
		} else {
			r.wantError(404, "not_found")
		}
	}
}

func TestCommandChangesRollBackWithoutAudit(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	minecraft := e.service(id, "minecraft", "running")
	running := e.storedCommand(owner, id, minecraft, "stop", "acked")
	e.exec(`UPDATE services SET stop_expected = true WHERE id = $1`, minecraft)
	e.exec(`ALTER TABLE audit_logs ADD CONSTRAINT block_writes CHECK (false) NOT VALID`)

	e.command(owner, e.service(id, "jellyfin", "running"), "start").wantError(500, "internal")
	e.finish(key, running, obj{"outcome": "failed"}).wantError(500, "internal")
	e.clk.Advance(time.Hour)
	if err := e.commands.TimeoutOverdue(context.Background()); err == nil {
		t.Error("the job reported no error")
	}
	if e.count(`SELECT count(*) FROM commands`) != 1 || e.commandStatus(running) != "acked" ||
		e.count(`SELECT count(*) FROM command_results`) != 0 || e.count(`SELECT count(*) FROM services WHERE stop_expected`) != 1 {
		t.Error("unrecorded work on commands was committed")
	}
}
