package handler_test

import (
	"context"
	"fmt"
	"math/rand/v2"
	"reflect"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

func (e *env) report(by session, serverID string, days int) obj {
	e.t.Helper()
	return e.do("GET", fmt.Sprintf("/api/v1/servers/%s/reports?days=%d", serverID, days), by.access, nil).want(200).json()
}

// commandAt adds a finished command to a service of its own.
func (e *env) commandAt(by session, serverID, action, status string, at time.Time) {
	e.t.Helper()
	id := e.storedCommand(by, serverID, e.service(serverID, uuid.NewString(), "running"), action, status)
	e.exec(`UPDATE commands SET created_at = $2 WHERE id = $1`, id, at)
}

func (e *env) alertAt(serverID, status string, at time.Time) {
	e.t.Helper()
	e.exec(`UPDATE alerts SET opened_at = $2 WHERE id = $1`, e.alert(serverID, status), at)
}

// daily returns the days of a report that have commands.
func daily(report obj) map[string]float64 {
	counts := map[string]float64{}
	for _, item := range report["daily_commands"].([]any) {
		if day := item.(obj); day["count"] != 0.0 {
			counts[day["date"].(string)] = day["count"].(float64)
		}
	}
	return counts
}

func TestReportFields(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	now := e.clk.Now()

	// A server without any history.
	day := func(date string, count float64) obj { return obj{"date": date, "count": count} }
	want := obj{
		"days": 7.0, "from": "2026-01-24T12:00:00Z", "to": "2026-01-31T12:00:00Z", "uptime_pct": nil, "offline_seconds": 0.0,
		"commands": obj{"total": 0.0, "succeeded": 0.0, "failed": 0.0, "denied": 0.0},
		"alerts":   obj{"opened": 0.0, "resolved": 0.0},
		"daily_commands": list(day("2026-01-25", 0), day("2026-01-26", 0), day("2026-01-27", 0), day("2026-01-28", 0), day("2026-01-29", 0),
			day("2026-01-30", 0), day("2026-01-31", 0)),
	}
	if got := e.report(owner, id, 7); !reflect.DeepEqual(got, want) {
		t.Errorf("empty report =\n%v, want\n%v", got, want)
	}

	// The figures of the example in docs/11-api-sozlesmesi.md.
	e.storeEvent(id, "online", now.AddDate(0, 0, -200))
	e.storeEvent(id, "offline", now.AddDate(0, 0, -5))
	e.storeEvent(id, "online", now.AddDate(0, 0, -5).Add(4320*time.Second))
	e.commandAt(owner, id, "start", "succeeded", now.Add(-time.Hour))
	e.commandAt(owner, id, "stop", "timeout", now.Add(-48*time.Hour))
	e.alertAt(id, "resolved", now.Add(-time.Hour))
	e.alertAt(id, "open", now.Add(-time.Hour))
	got := e.report(owner, id, 30)
	if len(got["daily_commands"].([]any)) != 30 || !reflect.DeepEqual(daily(got), map[string]float64{"2026-01-29": 1, "2026-01-31": 1}) {
		t.Errorf("daily commands = %v", got["daily_commands"])
	}
	delete(got, "daily_commands")
	if want := (obj{
		"days": 30.0, "from": "2026-01-01T12:00:00Z", "to": "2026-01-31T12:00:00Z", "uptime_pct": 99.8, "offline_seconds": 4320.0,
		"commands": obj{"total": 2.0, "succeeded": 1.0, "failed": 1.0, "denied": 0.0}, "alerts": obj{"opened": 2.0, "resolved": 1.0},
	}); !reflect.DeepEqual(got, want) {
		t.Errorf("report =\n%v, want\n%v", got, want)
	}
}

func TestReportUptime(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	from := e.clk.Now().AddDate(0, 0, -7)
	const hour, second = 3600.0, 1.0
	// after is the time of an event in seconds from the start of the period, which has 604800.
	type event struct {
		status string
		after  float64
	}
	on := func(after float64) event { return event{"online", after} }
	off := func(after float64) event { return event{"offline", after} }
	for name, c := range map[string]struct {
		events  []event
		uptime  any
		offline float64
	}{
		"never paired":                      {nil, nil, 0},
		"always online":                     {[]event{on(-48 * hour)}, 100.0, 0},
		"one outage":                        {[]event{on(-48 * hour), off(10 * hour), on(26.8 * hour)}, 90.0, 16.8 * hour},
		"several outages":                   {[]event{on(-48 * hour), off(-30 * hour), on(-20 * hour), off(hour), on(2 * hour), off(100 * hour), on(115.8 * hour)}, 90.0, 16.8 * hour},
		"offline at the start":              {[]event{on(-48 * hour), off(-hour), on(16.8 * hour)}, 90.0, 16.8 * hour},
		"offline at the end":                {[]event{on(-48 * hour), off(151.2 * hour)}, 90.0, 16.8 * hour},
		"offline all the time":              {[]event{on(-48 * hour), off(-24 * hour)}, 0.0, 168 * hour},
		"online again after the period":     {[]event{on(-48 * hour), off(-24 * hour), on(168*hour + second)}, 0.0, 168 * hour},
		"new":                               {[]event{on(84 * hour)}, 100.0, 0},
		"new with an outage":                {[]event{on(84 * hour), off(100 * hour), on(108.4 * hour)}, 90.0, 8.4 * hour},
		"new and seen only once":            {[]event{on(84 * hour), off(84 * hour)}, 0.0, 84 * hour},
		"seen only once before":             {[]event{on(-hour), off(-hour)}, 0.0, 168 * hour},
		"first online in this moment":       {[]event{on(168 * hour)}, nil, 0},
		"offline since this moment":         {[]event{on(-hour), off(168 * hour)}, 100.0, 0},
		"first online at the start":         {[]event{on(0)}, 100.0, 0},
		"offline from the start":            {[]event{on(-hour), off(0)}, 0.0, 168 * hour},
		"online again at the start":         {[]event{on(-2 * hour), off(-hour), on(0)}, 100.0, 0},
		"older events are cleaned up":       {[]event{off(84 * hour)}, 50.0, 84 * hour},
		"older events, offline before":      {[]event{off(-84 * hour), on(84 * hour)}, 50.0, 84 * hour},
		"rounded to one decimal":            {[]event{on(-hour), off(0), on(1512 * second)}, 99.8, 1512}, // 99.75
		"rounded down":                      {[]event{on(-hour), off(0), on(1513 * second)}, 99.7, 1513},
		"an outage too short for a decimal": {[]event{on(-hour), off(0), on(90 * second)}, 100.0, 90},
		"parts of a second":                 {[]event{on(-hour), off(0.2), on(0.8), off(1), on(2)}, 100.0, 2}, // 1.6 in all
	} {
		id := e.createServer(owner, "Ev")
		for i := len(c.events) - 1; i >= 0; i-- { // the order in the table does not matter
			event := c.events[i]
			e.storeEvent(id, event.status, from.Add(time.Duration(event.after*float64(time.Second))))
		}
		if v := e.report(owner, id, 7); v["uptime_pct"] != c.uptime || v["offline_seconds"] != c.offline {
			t.Errorf("%s: uptime = %v with %v s offline, want %v with %v s", name, v["uptime_pct"], v["offline_seconds"], c.uptime, c.offline)
		}
	}
}

// The state of every single second, written down one after the other, has to give the same
// result.
func TestReportUptimeOfRandomEvents(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	const seconds = 7 * 24 * 3600
	from := e.clk.Now().Add(-seconds * time.Second)
	random := rand.New(rand.NewPCG(1, 2))
	for round := range 40 {
		id := e.createServer(owner, "Ev")
		states := make([]string, seconds) // "" before the first event
		status := "online"
		at := random.IntN(2*seconds) - seconds
		if round%5 == 0 { // as the cleanup leaves it: the server was online before
			status = "offline"
			for i := range states {
				states[i] = "online"
			}
		}
		for at <= seconds {
			e.storeEvent(id, status, from.Add(time.Duration(at)*time.Second))
			for i := max(at, 0); i < seconds; i++ {
				states[i] = status
			}
			gap := random.IntN(seconds / (1 + random.IntN(20)))
			switch {
			case at < 0 && random.IntN(3) == 0:
				gap = -at // an event right at the start
			case at >= 0 && random.IntN(10) == 0:
				gap = seconds - at // or at the end
			case status == "online" && random.IntN(5) == 0:
				gap = 0 // silent after a single heartbeat
			case gap == 0:
				gap = 1
			}
			if at == seconds {
				break
			}
			at += gap
			if status == "online" {
				status = "offline"
			} else {
				status = "online"
			}
		}

		measured, offline := 0, 0
		for _, state := range states {
			if state != "" {
				measured++
			}
			if state == "offline" {
				offline++
			}
		}
		var uptime any
		if measured > 0 {
			uptime = float64((2000*(measured-offline)+measured)/(2*measured)) / 10
		}
		if v := e.report(owner, id, 7); v["uptime_pct"] != uptime || v["offline_seconds"] != float64(offline) {
			t.Errorf("round %d: uptime = %v with %v s offline, want %v with %d s; events %v",
				round, v["uptime_pct"], v["offline_seconds"], uptime, offline, e.statusEvents(id))
		}
	}
}

// The same with the events that heartbeats, silence and a new pairing leave.
func TestReportOfAnAgent(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	want := func(uptime any, offline time.Duration) {
		t.Helper()
		owner = e.refresh(owner.refresh).session(200)
		if v := e.report(owner, id, 7); v["uptime_pct"] != uptime || v["offline_seconds"] != offline.Seconds() {
			t.Errorf("uptime = %v with %v s offline, want %v with %v s", v["uptime_pct"], v["offline_seconds"], uptime, offline.Seconds())
		}
	}
	key := e.pairedAgent(owner, id)
	want(nil, 0) // paired, but never online

	e.heartbeat(key).want(200)
	e.clk.Advance(9 * time.Hour)
	e.heartbeat(key).want(200)
	want(100.0, 0)
	e.clk.Advance(time.Hour)
	if err := e.agents.MarkSilentOffline(context.Background()); err != nil {
		t.Fatal(err)
	}
	want(90.0, time.Hour) // since its last sign of life, not since somebody noticed

	e.heartbeat(key).want(200)
	e.clk.Advance(5 * time.Hour)
	e.heartbeat(key).want(200)
	want(93.3, time.Hour)

	// Without an agent it is offline until another one reports.
	owner = e.refresh(owner.refresh).session(200)
	e.revoke(owner, id).want(200)
	e.clk.Advance(3 * time.Hour)
	want(77.8, 4*time.Hour)
	key = e.pairedAgent(owner, id)
	e.clk.Advance(2 * time.Hour)
	e.heartbeat(key).want(200)
	want(70.0, 6*time.Hour)

	// After a year the cleanup leaves only the newest event, which still tells the state.
	// Here these are two, as the server went silent right after it came back.
	e.clk.Advance(2 * time.Minute)
	if err := e.agents.MarkSilentOffline(context.Background()); err != nil {
		t.Fatal(err)
	}
	other := e.createServer(owner, "Diğer")
	e.storeEvent(other, "offline", e.clk.Now().Add(-time.Hour))
	e.storeEvent(other, "online", e.clk.Now())
	e.clk.Advance(400 * 24 * time.Hour)
	e.cleanUp()
	if n := e.count(`SELECT count(*) FROM server_status_events WHERE server_id = $1`, id); n != 2 {
		t.Fatalf("%d events are left, want the last online and offline", n)
	}
	if n := e.count(`SELECT count(*) FROM server_status_events WHERE server_id = $1`, other); n != 1 {
		t.Fatalf("%d events of the other server are left, want the newest", n)
	}
	owner = e.login("a@serverhelm.test", testPassword).session(200)
	want(0.0, 7*24*time.Hour)
	id = other
	want(100.0, 0)
}

func TestReportCommands(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	e.addMember(id, operator, "operator")
	e.noServices(id, operator.userID)
	now := e.clk.Now()
	from := now.AddDate(0, 0, -7)

	for _, status := range []string{"queued", "sent", "acked", "succeeded", "succeeded", "succeeded", "failed", "rejected", "timeout"} {
		e.commandAt(owner, id, "restart", status, now.Add(-time.Hour))
	}
	e.commandAt(operator, id, "start", "succeeded", now.Add(-time.Hour))
	e.commandAt(owner, id, "logs_tail", "succeeded", now.Add(-time.Hour))
	e.commandAt(owner, id, "logs_tail", "failed", now.Add(-time.Hour))
	e.commandAt(owner, id, "stop", "succeeded", from) // the period includes its borders
	e.commandAt(owner, id, "stop", "succeeded", from.Add(-time.Microsecond))
	e.commandAt(owner, other, "stop", "succeeded", now.Add(-time.Hour))
	e.commandAt(owner, id, "stop", "succeeded", now)
	e.commandAt(owner, id, "stop", "succeeded", now.Add(time.Microsecond))

	minecraft := e.service(id, "minecraft", "running")
	for _, action := range []string{"start", "stop", "restart", "restart", "logs_tail"} {
		e.command(operator, minecraft, action).wantError(403, "forbidden")
	}
	denied := func(serverID string, at time.Time) {
		e.storedAudit(serverID, operator.userID, "command.denied", "denied", obj{"service_name": "minecraft", "action": "stop"}, at)
	}
	denied(id, from)
	denied(id, from.Add(-time.Microsecond))
	denied(other, now)
	e.storedAudit(id, owner.userID, "command.finished", "failed", obj{"service_name": "minecraft", "action": "stop"}, now)

	v := e.report(owner, id, 7)
	if want := (obj{"total": 12.0, "succeeded": 6.0, "failed": 3.0, "denied": 5.0}); !reflect.DeepEqual(v["commands"], want) {
		t.Errorf("commands = %v, want %v", v["commands"], want)
	}
	// The command from the afternoon of the 24th is in the period, but that day is not one
	// of the last seven.
	if got, want := daily(v), (map[string]float64{"2026-01-31": 11}); !reflect.DeepEqual(got, want) {
		t.Errorf("daily commands = %v, want %v", got, want)
	}
}

func TestReportAlerts(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	now := e.clk.Now()
	from := now.AddDate(0, 0, -7)
	e.alertAt(id, "open", now)
	e.alertAt(id, "acknowledged", now.Add(-time.Hour))
	e.alertAt(id, "resolved", now.Add(-time.Hour))
	e.alertAt(id, "resolved", from)
	e.alertAt(id, "resolved", from.Add(-time.Microsecond)) // resolved in the period, but opened before it
	e.alertAt(other, "resolved", now)
	e.exec(`UPDATE alerts SET resolved_at = $1 WHERE status = 'resolved'`, now)
	if v := e.report(owner, id, 7); !reflect.DeepEqual(v["alerts"], obj{"opened": 4.0, "resolved": 2.0}) {
		t.Errorf("alerts = %v", v["alerts"])
	}
}

// Days begin at midnight in Istanbul, three hours before UTC.
func TestReportDays(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	midnight := time.Date(2026, 1, 29, 21, 0, 0, 0, time.UTC)
	e.commandAt(owner, id, "start", "succeeded", midnight.Add(-time.Microsecond))
	e.commandAt(owner, id, "start", "failed", midnight)
	e.commandAt(owner, id, "start", "succeeded", midnight.Add(3*time.Hour)) // midnight in UTC
	want := map[string]float64{"2026-01-29": 1, "2026-01-30": 2}

	for _, c := range []struct {
		now   string
		first map[int]string // by number of days
		last  string
	}{
		{"2026-01-31T12:00:00Z", map[int]string{7: "2026-01-25", 30: "2026-01-02", 90: "2025-11-03"}, "2026-01-31"},
		{"2026-01-31T20:59:59.999999Z", map[int]string{7: "2026-01-25", 30: "2026-01-02", 90: "2025-11-03"}, "2026-01-31"},
		{"2026-01-31T21:00:00Z", map[int]string{7: "2026-01-26", 30: "2026-01-03", 90: "2025-11-04"}, "2026-02-01"},
	} {
		now, err := time.Parse(time.RFC3339, c.now)
		if err != nil {
			t.Fatal(err)
		}
		e.clk.Set(now)
		owner = e.refresh(owner.refresh).session(200)
		for days, first := range c.first {
			v := e.report(owner, id, days)
			var dates []string
			for _, item := range v["daily_commands"].([]any) {
				dates = append(dates, item.(obj)["date"].(string))
			}
			if len(dates) != days || dates[0] != first || dates[days-1] != c.last {
				t.Fatalf("%s: the last %d days = %v, want %s to %s", c.now, days, dates, first, c.last)
			}
			for i := range dates[1:] {
				before, _ := time.Parse(time.DateOnly, dates[i])
				if after := before.AddDate(0, 0, 1).Format(time.DateOnly); dates[i+1] != after {
					t.Errorf("%s: %s follows %s", c.now, dates[i+1], dates[i])
				}
			}
			if got := daily(v); !reflect.DeepEqual(got, want) {
				t.Errorf("%s: daily commands of %d days = %v, want %v", c.now, days, got, want)
			}
			if from := now.AddDate(0, 0, -days).Format(time.RFC3339Nano); v["days"] != float64(days) || v["from"] != from || v["to"] != c.now {
				t.Errorf("period = %v days, %v to %v, want %d days, %s to %s", v["days"], v["from"], v["to"], days, from, c.now)
			}
		}
	}

	// The time zone of the database session makes no difference.
	cfg := e.pool.Config()
	cfg.ConnConfig.RuntimeParams["timezone"] = "Pacific/Kiritimati"
	pool, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	report, err := service.NewReports(repository.NewStore(pool), e.clk).Get(context.Background(), uuid.MustParse(owner.userID), uuid.MustParse(id), 7)
	if err != nil {
		t.Fatal(err)
	}
	if got := report.Daily[3:6]; !reflect.DeepEqual(got, []service.DailyCommands{{Date: "2026-01-29", Count: 1}, {Date: "2026-01-30", Count: 2}, {Date: "2026-01-31"}}) {
		t.Errorf("daily commands in another session time zone = %v", got)
	}

	path := "/api/v1/servers/" + id + "/reports"
	for _, query := range []string{"", "?days=", "?days=0", "?days=1", "?days=8", "?days=365", "?days=-7", "?days=%2B7", "?days=07", "?days=7.0", "?days=7,30", "?days=week"} {
		e.do("GET", path+query, owner.access, nil).wantError(400, "bad_request")
	}
	e.do("GET", "/api/v1/servers/nope/reports?days=7", owner.access, nil).wantError(400, "bad_request")
}
