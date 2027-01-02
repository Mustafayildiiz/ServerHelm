package handler_test

import (
	"context"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
)

func (e *env) cleanUp() {
	e.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	if err := e.cleanup.Run(ctx); err != nil {
		e.t.Fatal(err)
	}
}

// retention is a row of the table "Saklama süreleri" in docs/04-veritabani.md.
type retention struct {
	table string
	keep  time.Duration
	// column holds the time from which keep counts.
	column string
	// left selects the rows that still have the data.
	left string
	// store adds a row with a time.
	store func(at time.Time)
}

func (e *env) retentions(owner session, serverID string) []retention {
	const day = 24 * time.Hour
	service := e.service(serverID, "minecraft", "running")
	return []retention{
		{"metric_samples", 7 * day, "ts", "true", func(at time.Time) { e.storeSample(serverID, at, 34, 61, 72, nil) }},
		{"metric_rollups", 365 * day, "bucket_start", "true", func(at time.Time) { e.storeRollup(serverID, at, 34) }},
		{"server_status_events", 365 * day, "occurred_at", "true", func(at time.Time) { e.storeEvent(serverID, "online", at) }},
		{"command_results", day, "finished_at", "output IS NOT NULL", func(at time.Time) {
			e.exec(`INSERT INTO command_results (command_id, success, message, output, finished_at) VALUES ($1, true, 'bitti', '', $2)`,
				e.storedCommand(owner, serverID, service, "logs_tail", "succeeded"), at)
		}},
		{"user_tokens", 7 * day, "expires_at", "true", func(at time.Time) {
			e.exec(`INSERT INTO user_tokens (user_id, purpose, token_hash, expires_at, created_at) VALUES ($1, 'email_verify', 'h', $2, $2)`, owner.userID, at)
		}},
		{"refresh_tokens", 7 * day, "expires_at", "true", func(at time.Time) {
			e.exec(`INSERT INTO refresh_tokens (user_id, family_id, token_hash, expires_at, created_at) VALUES ($1, gen_random_uuid(), gen_random_uuid()::text, $2, $2)`,
				owner.userID, at)
		}},
		{"agents", time.Hour, "pairing_expires_at", "true", func(at time.Time) {
			e.exec(`INSERT INTO agents (pairing_code_hash, pairing_secret_hash, pairing_expires_at, created_at) VALUES (gen_random_uuid()::text, 'h', $1, $1)`, at)
		}},
		{"notifications", 90 * day, "created_at", "true", func(at time.Time) {
			e.exec(`INSERT INTO notifications (user_id, title, body, push_status, created_at) VALUES ($1, 't', 'b', 'pending', $2)`, owner.userID, at)
		}},
	}
}

func (e *env) storeEvent(serverID, status string, at time.Time) {
	e.t.Helper()
	e.exec(`INSERT INTO server_status_events (server_id, status, occurred_at) VALUES ($1, $2, $3)`, serverID, status, at)
}

// clear empties the tables that also hold rows the test did not add.
func (e *env) clear(data []retention) {
	e.t.Helper()
	for _, d := range data {
		e.exec(`DELETE FROM ` + d.table)
	}
}

func (e *env) wantLeft(data []retention, want int) {
	e.t.Helper()
	for _, d := range data {
		if n := e.count(`SELECT count(*) FROM ` + d.table + ` WHERE ` + d.left); n != want {
			e.t.Errorf("%s: %d rows left, want %d", d.table, n, want)
		}
	}
}

func TestCleanup(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	data := e.retentions(owner, e.createServer(owner, "Ev"))
	e.clear(data)
	now := e.clk.Now()
	const expired = 2*testCleanupBatch + 1
	// A trigger notes how many rows each statement changes.
	e.exec(`CREATE TABLE batches (name text, size int)`)
	e.exec(`CREATE FUNCTION note_batch() RETURNS trigger LANGUAGE plpgsql AS $$
		BEGIN INSERT INTO batches SELECT TG_TABLE_NAME, count(*) FROM changed; RETURN NULL; END $$`)
	for _, d := range data {
		for i := range expired {
			d.store(now.Add(-d.keep - time.Duration(i)*time.Millisecond))
		}
		d.store(now.Add(-d.keep + time.Millisecond))
		d.store(now)
		event := "DELETE"
		if d.table == "command_results" {
			event = "UPDATE"
		}
		e.exec(`CREATE TRIGGER note_batch AFTER ` + event + ` ON ` + d.table + ` REFERENCING OLD TABLE AS changed FOR EACH STATEMENT EXECUTE FUNCTION note_batch()`)
	}

	e.cleanUp()
	e.wantLeft(data, 2)
	for _, d := range data {
		var sizes []int
		e.query(&sizes, `SELECT array_agg(size ORDER BY size DESC) FROM batches WHERE name = $1`, d.table)
		if !reflect.DeepEqual(sizes, []int{testCleanupBatch, testCleanupBatch, 1}) {
			t.Errorf("%s was cleaned in batches of %v", d.table, sizes)
		}
	}
	e.cleanUp()
	e.wantLeft(data, 2)
	e.clk.Advance(time.Millisecond)
	e.cleanUp()
	e.wantLeft(data, 1)
}

// What has no retention time stays forever.
func TestCleanupKeepsTheRest(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	service := e.service(id, "minecraft", "running")
	command := e.storedCommand(owner, id, service, "logs_tail", "succeeded")
	e.exec(`INSERT INTO command_results (command_id, success, message, output, finished_at) VALUES ($1, true, 'bitti', 'satır', now())`, command)
	e.exec(`INSERT INTO service_events (service_id, to_status, occurred_at) VALUES ($1, 'running', $2)`, service, e.clk.Now())
	e.alert(id, "resolved")
	e.exec(`UPDATE command_results SET finished_at = '2016-01-01'`)
	e.exec(`UPDATE commands SET created_at = '2016-01-01', finished_at = '2016-01-01', expires_at = '2016-01-01'`)
	e.exec(`UPDATE alerts SET opened_at = '2016-01-01', resolved_at = '2016-01-01', condition_cleared_at = '2016-01-01'`)
	e.exec(`UPDATE service_events SET occurred_at = '2016-01-01'`)
	e.exec(`UPDATE agents SET pairing_expires_at = '2016-01-01'`)
	// Not valid any more, but not expired either: a revoked token that is used again
	// ends its whole family.
	e.exec(`UPDATE refresh_tokens SET revoked_at = '2016-01-01', created_at = '2016-01-01'`)
	e.exec(`UPDATE user_tokens SET used_at = '2016-01-01', created_at = '2016-01-01'`)

	tables := []string{"commands", "command_results", "alerts", "service_events", "agents", "refresh_tokens", "user_tokens",
		"users", "servers", "services", "server_members", "alert_rules"}
	before := map[string]int{}
	for _, table := range tables {
		if before[table] = e.count(`SELECT count(*) FROM ` + table); before[table] == 0 {
			t.Fatalf("the test needs a row in %s", table)
		}
	}
	e.cleanUp()
	for _, table := range tables {
		if n := e.count(`SELECT count(*) FROM ` + table); n != before[table] {
			t.Errorf("%s: %d rows left, want %d", table, n, before[table])
		}
	}
	if n := e.count(`SELECT count(*) FROM command_results WHERE success AND message = 'bitti' AND output IS NULL`); n != 1 {
		t.Error("only the output of an old command goes away")
	}
	e.heartbeat(key).want(200)
}

func TestCleanupOfTheAuditLog(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.exec(`DELETE FROM audit_logs`)
	const day = 24 * time.Hour
	for action, age := range map[string]time.Duration{
		"new.record": 90*day - time.Millisecond, "no.address": 90 * day, "nearly.old": 365*day - time.Millisecond,
		"old.one": 365 * day, "old.two": 400 * day, "old.three": 500 * day, "account.deleted": 900 * day,
	} {
		e.storedAudit(id, owner.userID, action, "success", obj{}, e.clk.Now().Add(-age))
	}
	e.cleanUp()
	var left, withAddress []string
	e.query(&left, `SELECT array_agg(action ORDER BY action) FROM audit_logs`)
	e.query(&withAddress, `SELECT array_agg(action) FROM audit_logs WHERE ip IS NOT NULL`)
	if want := []string{"account.deleted", "nearly.old", "new.record", "no.address"}; !reflect.DeepEqual(left, want) {
		t.Errorf("left = %v, want %v", left, want)
	}
	if want := []string{"new.record"}; !reflect.DeepEqual(withAddress, want) {
		t.Errorf("with an address = %v, want %v", withAddress, want)
	}
}

func TestCleanupKeepsTheNewestStatusEvent(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	ago := func(days int) time.Time { return e.clk.Now().Add(-time.Duration(days) * 24 * time.Hour) }
	for name, c := range map[string]struct{ events, want []statusEvent }{
		"all old":        {[]statusEvent{{"online", ago(800)}, {"offline", ago(700)}, {"online", ago(500)}}, []statusEvent{{"online", ago(500)}}},
		"one old":        {[]statusEvent{{"online", ago(800)}}, []statusEvent{{"online", ago(800)}}},
		"a new one, too": {[]statusEvent{{"online", ago(800)}, {"offline", ago(3)}}, []statusEvent{{"offline", ago(3)}}},
		"single sign of life": { // both carry the time of the only heartbeat
			[]statusEvent{{"online", ago(900)}, {"online", ago(800)}, {"offline", ago(800)}}, []statusEvent{{"online", ago(800)}, {"offline", ago(800)}}},
	} {
		id := e.createServer(owner, "Ev")
		for _, event := range c.events {
			e.storeEvent(id, event.Status, event.At)
		}
		e.cleanUp()
		if got := e.statusEvents(id); !reflect.DeepEqual(got, c.want) {
			t.Errorf("%s: events = %v, want %v", name, got, c.want)
		}
	}
}

// The deletion of a server locks the same rows in another order. Waiting for them could
// deadlock.
func TestCleanupSkipsLockedRows(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	data := e.retentions(owner, e.createServer(owner, "Ev"))
	e.clear(data)
	tx, err := e.pool.Begin(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tx.Rollback(context.Background()) }()
	for _, d := range data {
		locked := e.clk.Now().Add(-d.keep - time.Hour)
		d.store(locked)
		d.store(locked.Add(time.Millisecond))
		d.store(e.clk.Now())
		if tag, err := tx.Exec(context.Background(), `SELECT 1 FROM `+d.table+` WHERE `+d.column+` = $1 FOR UPDATE`, locked); err != nil || tag.RowsAffected() != 1 {
			t.Fatalf("lock a row of %s: %v %v", d.table, tag, err)
		}
	}
	e.cleanUp()
	e.wantLeft(data, 2)
	if err := tx.Commit(context.Background()); err != nil {
		t.Fatal(err)
	}
	e.cleanUp()
	e.wantLeft(data, 1)
}

func TestCleanupGoesOnAfterAFailure(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	data := e.retentions(owner, e.createServer(owner, "Ev"))
	e.clear(data)
	for _, d := range data {
		d.store(e.clk.Now().Add(-d.keep))
		d.store(e.clk.Now())
	}
	e.exec(`CREATE FUNCTION refuse() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'refused'; END $$`)
	e.exec(`CREATE TRIGGER refuse BEFORE DELETE ON metric_samples FOR EACH ROW EXECUTE FUNCTION refuse()`)
	if err := e.cleanup.Run(context.Background()); err == nil || strings.Count(err.Error(), "refused") != 1 || !strings.Contains(err.Error(), "metric samples") {
		t.Errorf("err = %v, want the one of the metric samples", err)
	}
	e.wantLeft(data[:1], 2)
	e.wantLeft(data[1:], 1)
}

// Through the API: the log of a command can be read for a day.
func TestLogOutputExpires(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	service := e.service(id, uuid.NewString(), "running")
	command := e.storedCommand(owner, id, service, "logs_tail", "acked")
	e.finish(key, command, obj{"outcome": "succeeded", "output": "satır 1\n"}).want(204)
	for _, step := range []struct {
		wait time.Duration
		want any
	}{{24*time.Hour - time.Millisecond, "satır 1\n"}, {time.Millisecond, nil}} {
		e.clk.Advance(step.wait)
		e.cleanUp()
		owner = e.refresh(owner.refresh).session(200)
		if got, want := e.commandJSON(owner, command)["result"], (obj{"success": true, "message": nil, "output": step.want}); !reflect.DeepEqual(got, want) {
			t.Errorf("result = %v, want %v", got, want)
		}
	}
}
