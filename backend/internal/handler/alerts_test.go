package handler_test

import (
	"context"
	"fmt"
	"reflect"
	"slices"
	"testing"
	"time"

	"github.com/google/uuid"
)

func (e *env) storedRule(serverID, metric string, durationS int) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO alert_rules (id, server_id, metric, duration_s, severity) VALUES ($1, $2, $3, $4, 'warning')`, id, serverID, metric, durationS)
	return id
}

// ruleID returns the id of a server's only rule of a kind.
func (e *env) ruleID(serverID, metric string) string {
	e.t.Helper()
	var id string
	e.query(&id, `SELECT id::text FROM alert_rules WHERE server_id = $1 AND metric = $2`, serverID, metric)
	return id
}

func (e *env) evaluate() {
	e.t.Helper()
	if err := e.alerts.Evaluate(context.Background()); err != nil {
		e.t.Fatal(err)
	}
}

// alertRow is an alert as the engine leaves it.
type alertRow struct {
	Title, Status string
	Opened        time.Time
	Cleared       bool // the condition is over
}

// alertRows returns a server's alerts, oldest first.
func (e *env) alertRows(serverID string) []alertRow {
	e.t.Helper()
	rows, err := e.pool.Query(context.Background(), `
		SELECT title, status, opened_at, condition_cleared_at IS NOT NULL FROM alerts WHERE server_id = $1 ORDER BY opened_at, title`, serverID)
	if err != nil {
		e.t.Fatal(err)
	}
	defer rows.Close()
	out := []alertRow{}
	for rows.Next() {
		var a alertRow
		if err := rows.Scan(&a.Title, &a.Status, &a.Opened, &a.Cleared); err != nil {
			e.t.Fatal(err)
		}
		a.Opened = a.Opened.UTC()
		out = append(out, a)
	}
	if err := rows.Err(); err != nil {
		e.t.Fatal(err)
	}
	return out
}

func (e *env) wantAlerts(serverID string, want ...alertRow) {
	e.t.Helper()
	if want == nil {
		want = []alertRow{}
	}
	if got := e.alertRows(serverID); !reflect.DeepEqual(got, want) {
		e.t.Fatalf("at %s alerts =\n%v, want\n%v", e.clk.Now().Format(time.TimeOnly), got, want)
	}
}

func openAlert(title string, at time.Time) alertRow {
	return alertRow{Title: title, Status: "open", Opened: at}
}

func (a alertRow) resolved() alertRow {
	a.Status, a.Cleared = "resolved", true
	return a
}

// watched is a server whose agent is online.
type watched struct {
	*env
	owner   session
	id, key string
}

func newWatched(t *testing.T) *watched {
	t.Helper()
	e := newEnv(t)
	w := &watched{env: e, owner: e.registerVerified("a@serverhelm.test")}
	w.id = e.createServer(w.owner, "Ev Sunucusu")
	w.key = e.pairedAgent(w.owner, w.id)
	e.heartbeat(w.key).want(200)
	return w
}

// after lets time pass with a healthy agent, and runs the engine.
func (w *watched) after(d time.Duration) {
	w.t.Helper()
	w.clk.Advance(d)
	w.heartbeat(w.key).want(200)
	w.evaluate()
}

// measure lets the agent report a CPU value every 30 s and runs the engine each time.
func (w *watched) measure(cpu ...float64) {
	w.t.Helper()
	for _, value := range cpu {
		w.clk.Advance(30 * time.Second)
		w.heartbeat(w.key).want(200)
		w.sendMetrics(w.key, sample(w.clk.Now(), value)).wantCounts(1, 0)
		w.evaluate()
	}
}

// signIn renews the owner's access token, which lasts 15 minutes.
func (w *watched) signIn() session {
	w.t.Helper()
	w.owner = w.refresh(w.owner.refresh).session(200)
	return w.owner
}

func TestMetricAlert(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	high := func(n int) []float64 { return slices.Repeat([]float64{95.4}, n) }

	// The last good sample must be five minutes old.
	w.measure(90)
	w.measure(high(9)...)
	w.wantAlerts(w.id)
	w.measure(high(1)...)
	first := openAlert("CPU %95", w.clk.Now())
	w.wantAlerts(w.id, first)

	var id string
	w.query(&id, `SELECT id::text FROM alerts`)
	want := obj{
		"id": id, "server_id": w.id, "server_name": "Ev Sunucusu", "service_id": nil, "service_name": nil,
		"rule_id": w.ruleID(w.id, "cpu"), "metric": "cpu", "severity": "warning", "threshold": 90.0, "value": 95.4,
		"title": "CPU %95", "status": "open", "opened_at": w.clk.Now().Format(time.RFC3339),
		"acknowledged_by": nil, "acknowledged_at": nil, "resolved_by": nil, "resolved_at": nil, "can_ack": true,
	}
	if got := w.do("GET", "/api/v1/alerts/"+id, w.owner.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("alert =\n%v, want\n%v", got, want)
	}
	if v := w.serverJSON(w.owner, w.id); v["health"] != "warning" || v["open_alert_count"] != 1.0 {
		t.Errorf("server = %v, %v", v["health"], v["open_alert_count"])
	}

	// No second alert while the first one lasts, whatever the value does.
	w.measure(99, 99, 91)
	w.wantAlerts(w.id, first)

	// One good sample is not enough, and they must be the last two.
	w.measure(50, 95, 90)
	w.wantAlerts(w.id, first)
	w.measure(90)
	w.wantAlerts(w.id, first.resolved())
	v := w.do("GET", "/api/v1/alerts/"+id, w.signIn().access, nil).want(200).json()
	if v["status"] != "resolved" || v["resolved_by"] != nil || v["resolved_at"] != w.clk.Now().Format(time.RFC3339) || v["value"] != 95.4 {
		t.Errorf("resolved alert = %v", v)
	}
	if v := w.serverJSON(w.owner, w.id); v["health"] != "ok" || v["open_alert_count"] != 0.0 {
		t.Errorf("server = %v, %v", v["health"], v["open_alert_count"])
	}

	// The same condition opens a new alert, after the whole duration.
	w.measure(high(9)...)
	w.wantAlerts(w.id, first.resolved())
	w.measure(high(1)...)
	w.wantAlerts(w.id, first.resolved(), openAlert("CPU %95", w.clk.Now()))
	if n := w.count(`SELECT count(*) FROM audit_logs WHERE action LIKE 'alert%'`); n != 0 {
		t.Error("the engine wrote audit records")
	}
}

// TestMetricConditions stores samples directly and asks the engine once. The ages are in
// seconds; a negative one is ahead of the server's clock.
func TestMetricConditions(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	// The rule for memory never finds anything, but it looks back for an hour.
	w.exec(`DELETE FROM alert_rules WHERE metric NOT IN ('cpu', 'mem')`)
	w.exec(`UPDATE alert_rules SET duration_s = 3600 WHERE metric = 'mem'`)
	every30 := func(from, to int) (ages []int) {
		for age := from; age <= to; age += 30 {
			ages = append(ages, age)
		}
		return ages
	}
	for name, c := range map[string]struct {
		high, low []int
		opens     bool
	}{
		"no sample":                   {nil, nil, false},
		"80 % of the samples":         {every30(0, 210), nil, true},
		"70 % of the samples":         {every30(0, 180), nil, false},
		"gaps between the samples":    {[]int{10, 40, 100, 130, 160, 220, 250, 280}, nil, true},
		"one good sample":             {every30(0, 270), []int{135}, false},
		"good sample out of window":   {every30(0, 270), []int{300}, true},
		"good sample just in window":  {every30(0, 270), []int{299}, false},
		"the agent's clock is ahead":  {every30(-60, 150), nil, true},
		"good sample ahead of time":   {every30(0, 270), []int{-40}, false},
		"late samples of an old peak": {every30(330, 1500), nil, false},
		"old peak and few new":        {append(every30(330, 1500), 0, 30, 60), nil, false},
	} {
		w.exec(`DELETE FROM metric_samples`)
		w.exec(`DELETE FROM alerts`)
		for _, age := range c.high {
			w.storeSample(w.id, w.clk.Now().Add(-time.Duration(age)*time.Second), 91, 10, 10, nil)
		}
		for _, age := range c.low {
			w.storeSample(w.id, w.clk.Now().Add(-time.Duration(age)*time.Second), 90, 10, 10, nil)
		}
		w.evaluate()
		if opened := len(w.alertRows(w.id)) == 1; opened != c.opens {
			t.Errorf("%s: opened = %v, want %v", name, opened, c.opens)
		}
	}

	// Without a sensor there is no temperature, neither a high nor a good one.
	w.exec(`DELETE FROM metric_samples`)
	w.exec(`DELETE FROM alerts`)
	w.exec(`UPDATE alert_rules SET metric = 'temp', threshold = 75 WHERE metric = 'cpu'`)
	for age := 0; age < 300; age += 30 {
		var temp any
		if age >= 90 {
			temp = 80
		}
		w.storeSample(w.id, w.clk.Now().Add(-time.Duration(age)*time.Second), 10, 10, 10, temp)
	}
	w.evaluate()
	w.wantAlerts(w.id) // 7 of 10
	w.exec(`UPDATE metric_samples SET temp_c = 80 WHERE ts = $1`, w.clk.Now().Add(-90*time.Second))
	w.exec(`UPDATE metric_samples SET temp_c = 80.5 WHERE ts = $1`, w.clk.Now().Add(-60*time.Second))
	w.evaluate()
	hot := openAlert("Sıcaklık 81 °C", w.clk.Now())
	w.wantAlerts(w.id, hot)
	w.after(10 * time.Second)
	w.wantAlerts(w.id, hot)
}

func TestAlertTexts(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	w.exec(`DELETE FROM alert_rules`)
	for _, c := range []struct {
		metric, operator string
		threshold        float64
		durationS        int
		title, body      string
	}{
		{"cpu", "gt", 90, 300, "CPU %93", "Ev Sunucusu · son 5 dakikadır %90 üzerinde"},
		{"mem", "gt", 85, 60, "RAM %86", "Ev Sunucusu · son 1 dakikadır %85 üzerinde"},
		{"disk", "gt", 90.5, 600, "Disk %91", "Ev Sunucusu · son 10 dakikadır %90,5 üzerinde"},
		{"temp", "gt", 75, 150, "Sıcaklık 78 °C", "Ev Sunucusu · son 2 dakikadır 75 °C üzerinde"},
		{"mem", "lt", 95, 60, "RAM %86", "Ev Sunucusu · son 1 dakikadır %95 altında"},
		{"temp", "lt", 80, 60, "Sıcaklık 78 °C", "Ev Sunucusu · son 1 dakikadır 80 °C altında"},
	} {
		w.exec(`INSERT INTO alert_rules (server_id, metric, operator, threshold, duration_s, severity) VALUES ($1, $2, $3, $4, $5, 'critical')`,
			w.id, c.metric, c.operator, c.threshold, c.durationS)
	}
	for age := range 20 {
		w.storeSample(w.id, w.clk.Now().Add(-30*time.Second*time.Duration(age)), 92.5, 85.6, 91, 77.7)
	}
	w.evaluate()
	got := map[string]string{}
	rows, err := w.pool.Query(context.Background(), `SELECT n.title, n.body, a.title FROM notifications n JOIN alerts a ON a.id = n.alert_id`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	for rows.Next() {
		var title, body, alertTitle string
		if err := rows.Scan(&title, &body, &alertTitle); err != nil {
			t.Fatal(err)
		}
		if title != alertTitle {
			t.Errorf("notification %q for alert %q", title, alertTitle)
		}
		got[body] = title
	}
	want := map[string]string{
		"Ev Sunucusu · son 5 dakikadır %90 üzerinde":    "CPU %93",
		"Ev Sunucusu · son 1 dakikadır %85 üzerinde":    "RAM %86",
		"Ev Sunucusu · son 10 dakikadır %90,5 üzerinde": "Disk %91",
		"Ev Sunucusu · son 2 dakikadır 75 °C üzerinde":  "Sıcaklık 78 °C",
		"Ev Sunucusu · son 1 dakikadır %95 altında":     "RAM %86",
		"Ev Sunucusu · son 1 dakikadır 80 °C altında":   "Sıcaklık 78 °C",
	}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("notifications =\n%v, want\n%v", got, want)
	}
}

func TestAgentOfflineAlert(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	pending := w.createServer(w.owner, "Eşleşmedi")
	const title = "Ajan çevrimdışı"

	w.clk.Advance(2 * time.Minute)
	w.evaluate()
	w.wantAlerts(w.id)
	w.clk.Advance(time.Second)
	w.evaluate()
	first := openAlert(title, w.clk.Now())
	w.wantAlerts(w.id, first)
	if n := w.count(`SELECT count(*) FROM notifications WHERE title = $1 AND body = 'Ev Sunucusu · 2 dakikadır yanıt vermiyor'`, title); n != 1 {
		t.Errorf("%d notifications with the documented text, want 1", n)
	}
	if n := w.count(`SELECT count(*) FROM alerts WHERE severity = 'critical' AND metric = 'agent_offline' AND value IS NULL AND threshold IS NULL`); n != 1 {
		t.Error("the alert has wrong values")
	}
	if err := w.agents.MarkSilentOffline(context.Background()); err != nil {
		t.Fatal(err)
	}
	w.clk.Advance(10 * time.Minute)
	w.evaluate()
	w.wantAlerts(w.id, first)
	if v := w.serverJSON(w.owner, w.id); v["health"] != "offline" || v["open_alert_count"] != 1.0 {
		t.Errorf("server = %v, %v", v["health"], v["open_alert_count"])
	}

	// Only a heartbeat ends it, not a rule that has become more patient.
	w.do("PATCH", "/api/v1/alert-rules/"+w.ruleID(w.id, "agent_offline"), w.owner.access, obj{"duration_s": 3600}).want(200)
	w.evaluate()
	w.wantAlerts(w.id, first)
	w.do("PATCH", "/api/v1/alert-rules/"+w.ruleID(w.id, "agent_offline"), w.owner.access, obj{"duration_s": 90}).want(200)
	w.heartbeat(w.key).want(200)
	w.evaluate()
	w.wantAlerts(w.id, first.resolved())

	// A heartbeat between two runs also ends the old alert, and the silence after it counts.
	w.clk.Advance(91 * time.Second)
	w.evaluate()
	second := openAlert(title, w.clk.Now())
	w.wantAlerts(w.id, first.resolved(), second)
	w.heartbeat(w.key).want(200)
	w.clk.Advance(91 * time.Second)
	w.evaluate()
	w.wantAlerts(w.id, first.resolved(), second.resolved(), openAlert(title, w.clk.Now()))
	w.wantAlerts(pending)
}

func TestServiceDownAlert(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	state := func(minecraft string) {
		w.sync(w.key, reported("minecraft", minecraft), reported("jellyfin", "stopped")).want(204)
	}

	// jellyfin has never been seen running.
	state("running")
	w.after(time.Hour)
	w.wantAlerts(w.id)

	state("stopped")
	w.after(9 * time.Second)
	w.wantAlerts(w.id)
	w.after(time.Second)
	first := openAlert("minecraft durdu", w.clk.Now())
	w.wantAlerts(w.id, first)
	if n := w.count(`SELECT count(*) FROM notifications WHERE title = 'minecraft durdu' AND body = 'Ev Sunucusu · beklenmedik şekilde durdu'`); n != 1 {
		t.Errorf("%d notifications with the documented text, want 1", n)
	}
	v := w.do("GET", "/api/v1/alerts", w.signIn().access, nil).want(200).json()["items"].([]any)[0].(obj)
	if v["service_id"] != w.serviceID(w.id, "minecraft") || v["service_name"] != "minecraft" || v["severity"] != "critical" || v["value"] != nil || v["threshold"] != nil {
		t.Errorf("alert = %v", v)
	}

	// Neither a removed nor a starting container is a running one.
	for _, s := range []string{"restarting", "stopped"} {
		state(s)
		w.after(time.Minute)
		w.wantAlerts(w.id, first)
	}
	w.sync(w.key, reported("jellyfin", "stopped")).want(204)
	w.after(time.Minute)
	w.wantAlerts(w.id, first)
	state("unhealthy")
	w.evaluate()
	w.wantAlerts(w.id, first.resolved())

	// A container that is removed at once is also down, and stays so for one alert only.
	w.after(time.Minute)
	state("stopped")
	w.after(6 * time.Second)
	w.sync(w.key, reported("jellyfin", "stopped")).want(204)
	w.after(4 * time.Second)
	second := openAlert("minecraft durdu", w.clk.Now())
	w.wantAlerts(w.id, first.resolved(), second)

	// It ran between two runs of the engine and stopped again.
	state("running")
	w.clk.Advance(time.Second)
	state("stopped")
	w.after(4 * time.Second)
	w.wantAlerts(w.id, first.resolved(), second.resolved())
	w.after(6 * time.Second)
	third := openAlert("minecraft durdu", w.clk.Now())
	w.wantAlerts(w.id, first.resolved(), second.resolved(), third)

	// The other service counts from now on.
	w.sync(w.key, reported("minecraft", "stopped"), reported("jellyfin", "running")).want(204)
	w.sync(w.key, reported("minecraft", "stopped"), reported("jellyfin", "stopped")).want(204)
	w.after(10 * time.Second)
	w.wantAlerts(w.id, first.resolved(), second.resolved(), third, openAlert("jellyfin durdu", w.clk.Now()))
}

func TestServiceRuleForOneService(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	w.sync(w.key, reported("minecraft", "running"), reported("jellyfin", "running")).want(204)
	w.do("DELETE", "/api/v1/alert-rules/"+w.ruleID(w.id, "service_down"), w.owner.access, nil).want(204)
	w.do("POST", "/api/v1/servers/"+w.id+"/alert-rules", w.owner.access, obj{
		"metric": "service_down", "service_id": w.serviceID(w.id, "jellyfin"), "duration_s": 60, "severity": "warning",
	}).want(201)
	w.sync(w.key).want(204)
	w.after(59 * time.Second)
	w.wantAlerts(w.id)
	w.after(time.Second)
	w.wantAlerts(w.id, openAlert("jellyfin durdu", w.clk.Now()))
}

// TestAppCommandsRaiseNoAlert plays the commands of the app with everything an agent may
// report meanwhile. Only a stop that nobody asked for is an alert.
func TestAppCommandsRaiseNoAlert(t *testing.T) {
	t.Parallel()
	succeeded := obj{"outcome": "succeeded"}
	start := func(t *testing.T) (w *watched, state func(string), give func(action string) string) {
		w = newWatched(t)
		state = func(s string) { w.sync(w.key, reported("minecraft", s)).want(204) }
		state("running")
		w.after(time.Minute)
		give = func(action string) string {
			w.command(w.signIn(), w.serviceID(w.id, "minecraft"), action).want(202)
			return w.fetch(w.key)[0]
		}
		return w, state, give
	}

	t.Run("stop", func(t *testing.T) {
		t.Parallel()
		w, state, give := start(t)
		id := give("stop")
		state("stopped") // the news may overtake the acknowledgement
		w.after(20 * time.Second)
		w.wantAlerts(w.id)
		w.ack(w.key, id).want(204)
		w.after(20 * time.Second)
		w.finish(w.key, id, succeeded).want(204)
		w.after(24 * time.Hour)
		w.wantAlerts(w.id)

		// Started and stopped on the machine itself.
		state("running")
		w.after(time.Minute)
		state("stopped")
		w.after(10 * time.Second)
		w.wantAlerts(w.id, openAlert("minecraft durdu", w.clk.Now()))
	})
	t.Run("restart", func(t *testing.T) {
		t.Parallel()
		w, state, give := start(t)
		id := give("restart")
		w.ack(w.key, id).want(204)
		state("stopped")
		w.after(time.Minute) // it takes long to stop
		w.wantAlerts(w.id)
		w.finish(w.key, id, succeeded).want(204)
		w.after(9 * time.Second) // the result may overtake the news
		w.wantAlerts(w.id)
		state("running")
		w.after(time.Minute)
		w.wantAlerts(w.id)
	})
	t.Run("restart that leaves it stopped", func(t *testing.T) {
		t.Parallel()
		w, state, give := start(t)
		id := give("restart")
		w.ack(w.key, id).want(204)
		state("stopped")
		w.after(time.Minute)
		w.finish(w.key, id, obj{"outcome": "failed", "message": "port in use"}).want(204)
		w.after(9 * time.Second)
		w.wantAlerts(w.id)
		w.after(time.Second)
		w.wantAlerts(w.id, openAlert("minecraft durdu", w.clk.Now()))
	})
	t.Run("start after a stop", func(t *testing.T) {
		t.Parallel()
		w, state, give := start(t)
		id := give("stop")
		w.ack(w.key, id).want(204)
		state("stopped")
		w.finish(w.key, id, succeeded).want(204)
		w.after(24 * time.Hour)
		id = give("start")
		w.ack(w.key, id).want(204)
		w.after(20 * time.Second)
		w.wantAlerts(w.id)
		w.finish(w.key, id, succeeded).want(204) // from here on, a stop is not expected any more
		w.after(9 * time.Second)
		w.wantAlerts(w.id)
		state("running")
		w.after(time.Minute)
		w.wantAlerts(w.id)
	})

	// A service that was stopped in the app stays stopped when it cannot be started.
	for _, action := range []string{"start", "restart"} {
		for _, outcome := range []string{"failed", "timeout"} {
			t.Run(action+" "+outcome+" after a stop", func(t *testing.T) {
				t.Parallel()
				w, state, give := start(t)
				id := give("stop")
				w.ack(w.key, id).want(204)
				state("stopped")
				w.finish(w.key, id, succeeded).want(204)
				w.after(time.Hour)
				id = give(action)
				w.ack(w.key, id).want(204)
				if outcome == "failed" {
					w.finish(w.key, id, obj{"outcome": "failed", "message": "port in use"}).want(204)
				} else {
					w.after(2 * time.Minute)
					w.timeOut()
				}
				if got := w.commandStatus(id); got != outcome {
					t.Fatalf("the command is %s, want %s", got, outcome)
				}
				state("stopped")
				w.after(24 * time.Hour)
				w.wantAlerts(w.id)

				// Later it does start, and crashes.
				state("running")
				w.after(time.Minute)
				state("stopped")
				w.after(10 * time.Second)
				w.wantAlerts(w.id, openAlert("minecraft durdu", w.clk.Now()))
			})
		}
	}

	// The agent acknowledged a stop and was not heard of for a while.
	lose := func(t *testing.T) (w *watched, state func(string)) {
		w, state, give := start(t)
		w.do("DELETE", "/api/v1/alert-rules/"+w.ruleID(w.id, "agent_offline"), w.signIn().access, nil).want(204)
		w.ack(w.key, give("stop")).want(204)
		w.clk.Advance(2 * time.Minute)
		if err := w.agents.MarkSilentOffline(context.Background()); err != nil {
			t.Fatal(err)
		}
		if n := w.count(`SELECT count(*) FROM servers WHERE id = $1 AND status = 'offline'`, w.id); n != 1 {
			t.Fatal("the server is not offline")
		}
		w.timeOut()
		if n := w.count(`SELECT count(*) FROM commands WHERE status = 'timeout'`); n != 1 {
			t.Fatal("the stop did not time out")
		}
		w.evaluate()
		w.clk.Advance(time.Hour)
		return w, state
	}
	t.Run("lost stop of a service that still runs", func(t *testing.T) {
		t.Parallel()
		w, state := lose(t)
		w.after(0)
		state("running")
		w.after(time.Minute)
		w.wantAlerts(w.id)
		state("stopped") // a crash
		w.after(10 * time.Second)
		w.wantAlerts(w.id, openAlert("minecraft durdu", w.clk.Now()))
	})
	t.Run("lost stop of a service that stopped", func(t *testing.T) {
		t.Parallel()
		w, state := lose(t)
		w.after(0)
		state("stopped")
		w.after(24 * time.Hour)
		w.wantAlerts(w.id)
	})
	t.Run("stop that times out online", func(t *testing.T) {
		t.Parallel()
		w, state, give := start(t)
		w.ack(w.key, give("stop")).want(204)
		state("running") // still shutting down
		w.after(2 * time.Minute)
		w.timeOut()
		state("running")
		w.after(time.Minute)
		w.wantAlerts(w.id)
		state("stopped")
		w.after(10 * time.Second)
		w.wantAlerts(w.id, openAlert("minecraft durdu", w.clk.Now()))
	})
}

func TestAlertsFreezeWhileOffline(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	w.do("DELETE", "/api/v1/alert-rules/"+w.ruleID(w.id, "agent_offline"), w.owner.access, nil).want(204)
	high := func() {
		for age := range 10 {
			w.exec(`INSERT INTO metric_samples (server_id, ts, received_at, cpu_pct, mem_pct, disk_pct, net_rx_bps, net_tx_bps)
				VALUES ($1, $2, $2, 95, 10, 10, 1, 1) ON CONFLICT DO NOTHING`, w.id, w.clk.Now().Add(-30*time.Second*time.Duration(age)))
		}
	}
	w.sync(w.key, reported("minecraft", "running")).want(204)

	// Nothing opens while the agent is silent, even before the server is marked offline.
	w.clk.Advance(85 * time.Second)
	w.sync(w.key, reported("minecraft", "stopped")).want(204)
	w.clk.Advance(15 * time.Second)
	high()
	w.evaluate()
	w.wantAlerts(w.id)
	if err := w.agents.MarkSilentOffline(context.Background()); err != nil {
		t.Fatal(err)
	}
	w.clk.Advance(time.Minute)
	high()
	w.evaluate()
	w.wantAlerts(w.id)

	// Back online the metrics count at once. The state of the service is old news until
	// the agent has had time to correct it.
	w.heartbeat(w.key).want(200)
	w.evaluate()
	cpu := openAlert("CPU %95", w.clk.Now())
	w.wantAlerts(w.id, cpu)
	w.after(9 * time.Second)
	w.wantAlerts(w.id, cpu)
	w.after(time.Second)
	service := openAlert("minecraft durdu", w.clk.Now())
	w.wantAlerts(w.id, cpu, service)

	// Nothing ends, either.
	w.clk.Advance(91 * time.Second)
	w.sync(w.key, reported("minecraft", "running")).want(204)
	w.storeSample(w.id, w.clk.Now(), 10, 10, 10, nil)
	w.storeSample(w.id, w.clk.Now().Add(-30*time.Second), 10, 10, 10, nil)
	w.evaluate()
	w.wantAlerts(w.id, cpu, service)
	w.heartbeat(w.key).want(200)
	w.evaluate()
	w.wantAlerts(w.id, cpu.resolved(), service.resolved())
}

func TestResolvedAlertStaysClosed(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	w.sync(w.key, reported("minecraft", "running")).want(204)
	w.sync(w.key, reported("minecraft", "stopped")).want(204)
	w.after(10 * time.Second)
	first := openAlert("minecraft durdu", w.clk.Now())
	w.wantAlerts(w.id, first)
	var id string
	w.query(&id, `SELECT id::text FROM alerts`)

	w.after(time.Minute)
	resolvedAt := w.clk.Now().Format(time.RFC3339)
	w.do("POST", "/api/v1/alerts/"+id+"/resolve", w.owner.access, nil).want(200)
	first.Status = "resolved"
	w.after(time.Hour)
	w.wantAlerts(w.id, first) // stopped all the time

	// The end of the condition does not change who resolved it and when.
	w.sync(w.key, reported("minecraft", "running")).want(204)
	w.after(10 * time.Second)
	w.wantAlerts(w.id, first.resolved())
	v := w.do("GET", "/api/v1/alerts/"+id, w.signIn().access, nil).want(200).json()
	if by, _ := v["resolved_by"].(obj); by["id"] != w.owner.userID || v["resolved_at"] != resolvedAt {
		t.Errorf("resolved by %v at %v, want the owner at %s", v["resolved_by"], v["resolved_at"], resolvedAt)
	}
	w.sync(w.key, reported("minecraft", "stopped")).want(204)
	w.after(10 * time.Second)
	w.wantAlerts(w.id, first.resolved(), openAlert("minecraft durdu", w.clk.Now()))
	if n := w.count(`SELECT count(*) FROM notifications`); n != 2 {
		t.Errorf("%d notifications, want one for each new alert", n)
	}
}

func TestRuleChangesWithActiveAlert(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	rule := "/api/v1/alert-rules/" + w.ruleID(w.id, "cpu")
	patch := func(body obj) { w.do("PATCH", rule, w.signIn().access, body).want(200) }
	w.measure(slices.Repeat([]float64{95}, 8)...)
	first := openAlert("CPU %95", w.clk.Now())
	w.wantAlerts(w.id, first)

	// Another severity or duration is for the next alert.
	patch(obj{"severity": "critical", "duration_s": 240})
	w.evaluate()
	w.wantAlerts(w.id, first)
	if n := w.count(`SELECT count(*) FROM alerts WHERE severity = 'warning'`); n != 1 {
		t.Error("the severity of an open alert changed")
	}
	// With another threshold the condition may be over.
	patch(obj{"threshold": 96})
	w.evaluate()
	w.wantAlerts(w.id, first.resolved())

	// Off and on again: the alert ends at once, and the condition counts anew.
	patch(obj{"threshold": 90})
	w.after(10 * time.Second)
	second := openAlert("CPU %95", w.clk.Now())
	w.wantAlerts(w.id, first.resolved(), second)
	patch(obj{"enabled": false})
	w.wantAlerts(w.id, first.resolved(), second.resolved())
	w.after(10 * time.Second)
	w.wantAlerts(w.id, first.resolved(), second.resolved())
	patch(obj{"enabled": true})
	w.after(10 * time.Second)
	third := openAlert("CPU %95", w.clk.Now())
	w.wantAlerts(w.id, first.resolved(), second.resolved(), third)

	// The alerts of a deleted rule stay in the history.
	w.do("DELETE", rule, w.owner.access, nil).want(204)
	w.wantAlerts(w.id, first.resolved(), second.resolved(), third.resolved())
	w.after(10 * time.Second)
	w.wantAlerts(w.id, first.resolved(), second.resolved(), third.resolved())
	if n := w.count(`SELECT count(*) FROM alerts WHERE rule_id IS NULL AND resolved_by IS NULL AND resolved_at IS NOT NULL`); n != 3 {
		t.Errorf("%d alerts without a rule, want 3", n)
	}
}

func TestAlertsEndWithTheAgent(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	w.sync(w.key, reported("minecraft", "running"), reported("jellyfin", "running")).want(204)
	w.sync(w.key).want(204)
	w.after(10 * time.Second)
	at := w.clk.Now()
	w.wantAlerts(w.id, openAlert("jellyfin durdu", at), openAlert("minecraft durdu", at))
	other := w.createServer(w.owner, "Diğer")
	w.alert(other, "open")

	w.revoke(w.owner, w.id).want(200)
	w.wantAlerts(w.id, openAlert("jellyfin durdu", at).resolved(), openAlert("minecraft durdu", at).resolved())
	if v := w.serverJSON(w.owner, w.id); v["health"] != "pending" || v["open_alert_count"] != 0.0 {
		t.Errorf("server = %v, %v", v["health"], v["open_alert_count"])
	}
	if n := w.count(`SELECT count(*) FROM alerts WHERE status = 'open'`); n != 1 {
		t.Error("the alert of another server ended")
	}
	w.clk.Advance(time.Hour)
	w.evaluate()
	if n := w.count(`SELECT count(*) FROM alerts`); n != 3 {
		t.Errorf("%d alerts, want no new one for a server without an agent", n)
	}

	// Deleting the server leaves the notifications, which lead nowhere any more.
	w.do("DELETE", "/api/v1/servers/"+w.id, w.signIn().access, nil).want(204)
	items := w.do("GET", "/api/v1/notifications", w.owner.access, nil).want(200).json()["items"].([]any)
	if len(items) != 2 || items[0].(obj)["alert_id"] != nil {
		t.Errorf("notifications = %v", items)
	}
}

func TestEngineOnSeveralServers(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	broken := w.createServer(w.owner, "Bozuk")
	brokenKey := w.pairedAgent(w.owner, broken)
	other := w.createServer(w.owner, "Diğer")
	otherKey := w.pairedAgent(w.owner, other)
	w.heartbeat(brokenKey).want(200)
	w.heartbeat(otherKey).want(200)
	w.exec(`CREATE FUNCTION refuse() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'refused'; END $$`)
	w.exec(fmt.Sprintf(`CREATE TRIGGER refuse BEFORE INSERT ON alerts FOR EACH ROW WHEN (NEW.server_id = '%s') EXECUTE FUNCTION refuse()`, broken))
	w.clk.Advance(3 * time.Minute)
	if err := w.alerts.Evaluate(context.Background()); err == nil {
		t.Error("the failure was not reported")
	}
	want := openAlert("Ajan çevrimdışı", w.clk.Now())
	w.wantAlerts(w.id, want)
	w.wantAlerts(other, want)
	w.wantAlerts(broken)
	w.exec(`DROP TRIGGER refuse ON alerts`)

	// An alert and its notifications belong together.
	w.exec(`CREATE TRIGGER refuse BEFORE INSERT ON notifications FOR EACH ROW EXECUTE FUNCTION refuse()`)
	if err := w.alerts.Evaluate(context.Background()); err == nil {
		t.Error("the failure was not reported")
	}
	w.wantAlerts(broken)
}

func TestEngineRaces(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	w.clk.Advance(3 * time.Minute)
	evaluate := func() response {
		if err := w.alerts.Evaluate(context.Background()); err != nil {
			t.Error(err)
		}
		return response{t: t}
	}
	w.race(w.id, evaluate, evaluate)
	first := openAlert("Ajan çevrimdışı", w.clk.Now())
	w.wantAlerts(w.id, first)

	// Whoever is first, no alert of a deleted rule stays open.
	rule := "/api/v1/alert-rules/" + w.ruleID(w.id, "agent_offline")
	w.exec(`DELETE FROM alerts`)
	w.race(w.id, evaluate, func() response { return w.doFrom("192.0.2.53", "DELETE", rule, w.owner.access, nil) })[1].want(204)
	w.wantAlerts(w.id, first.resolved())
	w.exec(`DELETE FROM alerts`)
	rule = "/api/v1/alert-rules/" + w.storedRule(w.id, "agent_offline", 90)
	w.race(w.id, func() response { return w.doFrom("192.0.2.53", "DELETE", rule, w.owner.access, nil) }, evaluate)[0].want(204)
	w.wantAlerts(w.id)

	// An agent that is revoked first leaves nothing to evaluate.
	w.storedRule(w.id, "agent_offline", 90)
	w.race(w.id, func() response { return w.revoke(w.owner, w.id) }, evaluate)[0].want(200)
	w.wantAlerts(w.id)
}

func TestListAlerts(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	viewer := e.registerVerified("b@serverhelm.test")
	home, office := e.createServer(owner, "Ev"), e.createServer(owner, "Ofis")
	e.addMember(home, viewer, "viewer")
	names := map[string]string{}
	add := func(name, serverID, status string, age time.Duration) {
		id := e.alert(serverID, status)
		names[id] = name
		e.exec(`UPDATE alerts SET opened_at = $1 WHERE id = $2`, e.clk.Now().Add(-age), id)
	}
	add("open", home, "open", time.Hour)
	add("seen", home, "acknowledged", 2*time.Hour)
	add("done", home, "resolved", 3*time.Hour)
	add("office", office, "open", 90*time.Minute)

	get := func(by session, query string) (got []string, page obj) {
		page = e.do("GET", "/api/v1/alerts"+query, by.access, nil).want(200).json()
		for _, item := range page["items"].([]any) {
			alert := item.(obj)
			got = append(got, names[alert["id"].(string)])
			if want := by.userID == owner.userID; alert["can_ack"] != want {
				t.Errorf("can_ack = %v, want %v", alert["can_ack"], want)
			}
		}
		return got, page
	}
	for _, c := range []struct {
		by    session
		query string
		want  []string
	}{
		{owner, "", []string{"open", "office", "seen", "done"}},
		{viewer, "", []string{"open", "seen", "done"}},
		{owner, "?status=open", []string{"open", "office"}},
		{owner, "?status=acknowledged,resolved", []string{"seen", "done"}},
		{owner, "?server_id=" + office, []string{"office"}},
		{owner, "?server_id=" + home + "&status=resolved", []string{"done"}},
		{viewer, "?server_id=" + home + "&status=open", []string{"open"}},
	} {
		if got, page := get(c.by, c.query); !reflect.DeepEqual(got, c.want) || page["next_cursor"] != nil {
			t.Errorf("%q = %v, want %v", c.query, got, c.want)
		}
	}
	e.do("GET", "/api/v1/alerts?server_id="+office, viewer.access, nil).wantError(404, "not_found")
	e.do("GET", "/api/v1/alerts?server_id="+uuid.NewString(), viewer.access, nil).wantError(404, "not_found")
	for _, query := range []string{"status=closed", "status=open,", "server_id=nope", "limit=0", "cursor=nope"} {
		e.do("GET", "/api/v1/alerts?"+query, owner.access, nil).wantError(400, "bad_request")
	}

	// Pages do not skip or repeat alerts of the same moment.
	e.exec(`UPDATE alerts SET opened_at = $1`, e.clk.Now())
	seen := map[string]bool{}
	query := "?limit=1"
	for range 4 {
		got, page := get(owner, query)
		if len(got) != 1 || seen[got[0]] {
			t.Fatalf("page = %v after %v", got, seen)
		}
		seen[got[0]] = true
		if cursor, more := page["next_cursor"].(string); more != (len(seen) < 4) {
			t.Fatalf("next_cursor = %v after %d alerts", page["next_cursor"], len(seen))
		} else if more {
			query = "?limit=1&cursor=" + cursor
		}
	}

	// Who leaves a server does not see its alerts any more.
	var alertID string
	e.query(&alertID, `SELECT id::text FROM alerts WHERE server_id = $1 LIMIT 1`, home)
	e.do("GET", "/api/v1/alerts/"+alertID, viewer.access, nil).want(200)
	e.do("DELETE", "/api/v1/servers/"+home+"/members/"+viewer.userID, owner.access, nil).want(204)
	e.do("GET", "/api/v1/alerts/"+alertID, viewer.access, nil).wantError(404, "not_found")
	if got, _ := get(viewer, ""); got != nil {
		t.Errorf("alerts after leaving = %v", got)
	}
}

func TestAcknowledgeAndResolveAlert(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	viewer := e.registerVerified("c@serverhelm.test")
	server := e.createServer(owner, "Ev")
	e.addMember(server, operator, "operator")
	e.addMember(server, viewer, "viewer")
	var name string
	e.query(&name, `SELECT display_name FROM users WHERE id = $1`, operator.userID)
	by := obj{"id": operator.userID, "display_name": name}
	id := e.alert(server, "open")
	path := "/api/v1/alerts/" + id

	want := e.do("GET", path, viewer.access, nil).want(200).json()
	if want["can_ack"] != false {
		t.Error("a viewer may handle alerts")
	}
	for _, action := range []string{"/ack", "/resolve"} {
		e.do("POST", path+action, viewer.access, nil).wantError(403, "forbidden")
	}
	if got := e.do("GET", path, viewer.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("a viewer changed the alert: %v", got)
	}

	acknowledgedAt := e.clk.Now()
	want["can_ack"], want["status"], want["acknowledged_by"], want["acknowledged_at"] = true, "acknowledged", by, acknowledgedAt.Format(time.RFC3339)
	if got := e.do("POST", path+"/ack", operator.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("acknowledged alert =\n%v, want\n%v", got, want)
	}
	if v := e.serverJSON(owner, server); v["open_alert_count"] != 1.0 || v["health"] != "pending" {
		t.Errorf("an acknowledged alert is not over: %v", v["open_alert_count"])
	}
	e.clk.Advance(time.Minute)
	if got := e.do("POST", path+"/ack", owner.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("the second acknowledgement changed the alert:\n%v, want\n%v", got, want)
	}

	resolvedAt := e.clk.Now()
	want["status"], want["resolved_by"], want["resolved_at"] = "resolved", by, resolvedAt.Format(time.RFC3339)
	if got := e.do("POST", path+"/resolve", operator.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
		t.Errorf("resolved alert =\n%v, want\n%v", got, want)
	}
	for _, action := range []string{"/ack", "/resolve"} {
		if v := e.do("POST", path+action, owner.access, nil).wantError(409, "alert_already_resolved"); v["message"] != "Bu uyarı zaten çözülmüş." {
			t.Errorf("message = %v", v["message"])
		}
	}
	if v := e.serverJSON(owner, server); v["open_alert_count"] != 0.0 {
		t.Errorf("open_alert_count = %v, want 0", v["open_alert_count"])
	}

	audit := e.auditRows(`action LIKE 'alert.%'`)
	for i := range audit {
		audit[i].IP = ""
	}
	row := func(action string, at time.Time) auditRow {
		return auditRow{Actor: &operator.userID, Server: &server, Target: &id, Action: action, Result: "success", Type: "alert", Metadata: obj{"title": "CPU %92"}, CreatedAt: at}
	}
	if want := []auditRow{row("alert.acknowledged", acknowledgedAt), row("alert.resolved", resolvedAt)}; !reflect.DeepEqual(audit, want) {
		t.Errorf("audit records =\n%+v, want\n%+v", audit, want)
	}
	if n := e.count(`SELECT count(*) FROM notifications`); n != 0 {
		t.Error("handling an alert sent a notification")
	}

	// Of two who press at once only one resolves it.
	id = e.alert(server, "open")
	resolve := func(by session) func() response {
		return func() response {
			return e.doFrom("192.0.2.54", "POST", "/api/v1/alerts/"+id+"/resolve", by.access, nil)
		}
	}
	answers := e.race(server, resolve(owner), resolve(operator))
	answers[0].want(200)
	answers[1].wantError(409, "alert_already_resolved")
	// Nor does somebody who lost the permission while waiting.
	id = e.alert(server, "open")
	answers = e.race(server, func() response {
		return e.doFrom("192.0.2.55", "PATCH", "/api/v1/servers/"+server+"/members/"+operator.userID, owner.access, obj{"role": "viewer"})
	}, resolve(operator))
	answers[0].want(200)
	answers[1].wantError(403, "forbidden")
}
