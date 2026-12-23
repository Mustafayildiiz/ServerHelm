package handler_test

import (
	"context"
	"encoding/json"
	"fmt"
	"maps"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"
)

// sample returns a valid sample as an agent sends it.
func sample(ts time.Time, cpu float64) obj {
	return obj{"ts": ts, "cpu_pct": cpu, "mem_pct": 61.2, "disk_pct": 72.0, "temp_c": 54.5, "net_rx_bps": 1000, "net_tx_bps": 200}
}

func (e *env) sendMetrics(key string, samples ...any) response {
	e.t.Helper()
	return e.do("POST", "/agent/v1/metrics", key, obj{"samples": list(samples...)})
}

func (r response) wantCounts(accepted, dropped int) {
	r.t.Helper()
	if v := r.want(200).json(); !reflect.DeepEqual(v, obj{"accepted": float64(accepted), "dropped": float64(dropped)}) {
		r.t.Errorf("answer = %v, want %d accepted and %d dropped", v, accepted, dropped)
	}
}

// storedSamples returns the CPU value of every sample of a server by time.
func (e *env) storedSamples(serverID string) map[time.Time]float64 {
	e.t.Helper()
	rows, err := e.pool.Query(context.Background(), `SELECT ts, cpu_pct FROM metric_samples WHERE server_id = $1`, serverID)
	if err != nil {
		e.t.Fatal(err)
	}
	defer rows.Close()
	out := map[time.Time]float64{}
	for rows.Next() {
		var ts time.Time
		var cpu float64
		if err := rows.Scan(&ts, &cpu); err != nil {
			e.t.Fatal(err)
		}
		out[ts.UTC()] = cpu
	}
	if err := rows.Err(); err != nil {
		e.t.Fatal(err)
	}
	return out
}

// storeSample adds a sample without the API, so it may have any age.
func (e *env) storeSample(serverID string, ts time.Time, cpu, mem, disk float64, temp any) {
	e.t.Helper()
	e.exec(`INSERT INTO metric_samples (server_id, ts, received_at, cpu_pct, mem_pct, disk_pct, temp_c, net_rx_bps, net_tx_bps)
		VALUES ($1, $2, $2, $3, $4, $5, $6, 1, 1)`, serverID, ts, cpu, mem, disk, temp)
}

func (e *env) storeRollup(serverID string, hour time.Time, cpu float64) {
	e.t.Helper()
	e.exec(`INSERT INTO metric_rollups (server_id, bucket_start, sample_count, cpu_avg, cpu_max, mem_avg, mem_max, disk_max)
		VALUES ($1, $2, 120, $3, $3, $3, $3, $3)`, serverID, hour, cpu)
}

func (e *env) rollUp() {
	e.t.Helper()
	if err := e.metrics.RollUp(context.Background()); err != nil {
		e.t.Fatal(err)
	}
}

func (e *env) chart(by session, serverID, chartRange string) obj {
	e.t.Helper()
	return e.do("GET", "/api/v1/servers/"+serverID+"/metrics?range="+chartRange, by.access, nil).want(200).json()
}

func TestIngestMetrics(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	key := e.pairedAgent(owner, id)
	now := e.clk.Now()

	first := obj{"ts": now.Add(-time.Second), "cpu_pct": 34.5, "mem_pct": 61.2, "disk_pct": 72, "temp_c": 54.5, "net_rx_bps": 5_000_000_000, "net_tx_bps": 200}
	e.sendMetrics(key, first).wantCounts(1, 0)
	if n := e.count(`SELECT count(*) FROM metric_samples WHERE server_id = $1 AND ts = $2 AND received_at = $3 AND cpu_pct = 34.5::real
		AND mem_pct = 61.2::real AND disk_pct = 72 AND temp_c = 54.5 AND net_rx_bps = 5000000000 AND net_tx_bps = 200`, id, now.Add(-time.Second), now); n != 1 {
		t.Error("the sample was not stored as it was sent")
	}

	// A repeated request gets the same answer and changes nothing, even with other
	// values. The new samples in it are stored.
	e.clk.Advance(5 * time.Second)
	repeated := maps.Clone(first)
	repeated["cpu_pct"] = 99
	e.sendMetrics(key, first).wantCounts(1, 0)
	next := sample(now, 40)
	e.sendMetrics(key, repeated, next, next).wantCounts(3, 0)
	want := map[time.Time]float64{now.Add(-time.Second): 34.5, now: 40}
	if got := e.storedSamples(id); !reflect.DeepEqual(got, want) {
		t.Errorf("samples = %v, want %v", got, want)
	}
	if n := e.count(`SELECT count(*) FROM metric_samples WHERE received_at = $1`, now); n != 1 {
		t.Error("a repeated sample replaced the stored one")
	}

	// The same time on another server is another sample.
	e.sendMetrics(e.pairedAgent(owner, other), sample(now, 50)).wantCounts(1, 0)
	if got := e.storedSamples(other); !reflect.DeepEqual(got, map[time.Time]float64{now: 50}) {
		t.Errorf("samples of the other server = %v", got)
	}
	if got := e.storedSamples(id); !reflect.DeepEqual(got, want) {
		t.Errorf("another agent changed the samples: %v", got)
	}
}

func TestSampleValidation(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	now := e.clk.Now()
	with := func(field string, value any) obj {
		s := sample(now, 34)
		s[field] = value
		return s
	}
	without := func(field string) obj {
		s := sample(now, 34)
		delete(s, field)
		return s
	}

	for name, c := range map[string]struct {
		sample obj
		want   time.Time // when it is stored, zero if it is dropped
	}{
		"valid":                {sample(now, 34), now},
		"another time zone":    {with("ts", "2026-01-31T14:59:00+03:00"), now.Add(-time.Minute)},
		"an hour old":          {with("ts", now.Add(-time.Hour)), now.Add(-time.Hour)},
		"older than an hour":   {with("ts", now.Add(-time.Hour-time.Millisecond)), time.Time{}},
		"60 s ahead":           {with("ts", now.Add(time.Minute)), now.Add(time.Minute)},
		"more than 60 s ahead": {with("ts", now.Add(time.Minute+time.Millisecond)), now},
		"far ahead":            {with("ts", "9999-12-31T23:59:59Z"), now},
		"no time":              {without("ts"), time.Time{}},
		"cpu 0":                {with("cpu_pct", 0.0), now},
		"cpu 100":              {with("cpu_pct", 100.0), now},
		"cpu below 0":          {with("cpu_pct", -0.1), time.Time{}},
		"cpu above 100":        {with("cpu_pct", 100.1), time.Time{}},
		"cpu null":             {with("cpu_pct", nil), time.Time{}},
		"no cpu":               {without("cpu_pct"), time.Time{}},
		"mem below 0":          {with("mem_pct", -1), time.Time{}},
		"mem above 100":        {with("mem_pct", 101), time.Time{}},
		"no mem":               {without("mem_pct"), time.Time{}},
		"disk below 0":         {with("disk_pct", -1), time.Time{}},
		"disk above 100":       {with("disk_pct", 1e300), time.Time{}},
		"no disk":              {without("disk_pct"), time.Time{}},
		"no sensor":            {with("temp_c", nil), now},
		"frost":                {with("temp_c", -5.5), now},
		"endless heat":         {with("temp_c", 1e300), time.Time{}},
		"negative speed":       {with("net_rx_bps", -1), time.Time{}},
		"no speed":             {without("net_tx_bps"), time.Time{}},
	} {
		t.Run(name, func(t *testing.T) {
			e.t = t
			e.exec(`DELETE FROM metric_samples`)
			// The rest of the request is not affected.
			good := now.Add(-2 * time.Second)
			want := map[time.Time]float64{good: 12}
			accepted, dropped := 1, 1
			if !c.want.IsZero() {
				accepted, dropped = 2, 0
				want[c.want] = c.sample["cpu_pct"].(float64)
			}
			e.sendMetrics(key, c.sample, sample(good, 12)).wantCounts(accepted, dropped)
			if got := e.storedSamples(id); !reflect.DeepEqual(got, want) {
				t.Errorf("samples = %v, want %v", got, want)
			}
			e.serverJSON(owner, id) // whatever was stored can be shown
		})
	}
}

// An agent whose clock is far ahead sends its buffer. All samples get the time of the
// request, and the newest one is the best for it.
func TestSamplesFromTheFuture(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	now := e.clk.Now()
	e.sendMetrics(e.pairedAgent(owner, id), sample(now.Add(time.Hour), 10), sample(now.Add(time.Hour+30*time.Second), 20)).wantCounts(2, 0)
	if got := e.storedSamples(id); !reflect.DeepEqual(got, map[time.Time]float64{now: 20}) {
		t.Errorf("samples = %v, want the newest one at the time of the request", got)
	}
}

func TestMetricsRequestInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	path := "/agent/v1/metrics"
	now := e.clk.Now()

	many := list()
	for i := range 121 { // oldest first, as the buffer of an agent
		many = append(many, sample(now.Add(time.Duration(i-120)*30*time.Second), 34))
	}
	for _, body := range []any{obj{}, obj{"samples": nil}, obj{"samples": many}} {
		e.do("POST", path, key, body).wantField("samples")
	}
	for _, body := range []any{nil, "text", obj{"samples": "text"}, obj{"samples": list("text")},
		obj{"samples": list(obj{"ts": "yesterday"})}, obj{"samples": list(obj{"cpu_pct": "34"})}} {
		e.do("POST", path, key, body).wantError(400, "bad_request")
	}
	e.sendMetrics(key).wantCounts(0, 0)
	if n := len(e.storedSamples(id)); n != 0 {
		t.Errorf("rejected requests stored %d samples", n)
	}

	// The buffer of a whole hour fits in one request.
	e.sendMetrics(key, many[:120]...).wantCounts(120, 0)
	if n := len(e.storedSamples(id)); n != 120 {
		t.Errorf("%d samples stored, want 120", n)
	}
}

// The samples of a request that waits while its agent is revoked or the server deleted
// are not stored.
func TestMetricsRaceWithTheEndOfTheAgent(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	for name, end := range map[string]string{
		"revoked": `WITH revoked AS (UPDATE agents SET revoked_at = now() WHERE server_id = $1) SELECT pg_backend_pid() FROM servers WHERE id = $1 FOR UPDATE`,
		"deleted": `DELETE FROM servers WHERE id = $1 RETURNING pg_backend_pid()`,
	} {
		t.Run(name, func(t *testing.T) {
			e.t = t
			id := e.createServer(owner, "Ev")
			key := e.pairedAgent(owner, id)
			e.raceBehind(end, list(id), func() response { return e.sendMetrics(key, sample(e.clk.Now(), 34)) })[0].wantError(401, "agent_revoked")
			if n := len(e.storedSamples(id)); n != 0 {
				t.Errorf("%d samples were stored", n)
			}
		})
	}
}

func TestLatestMetrics(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	key := e.pairedAgent(owner, id)
	want := func(want any) {
		t.Helper()
		if got := e.serverJSON(owner, id)["latest_metrics"]; !reflect.DeepEqual(got, want) {
			t.Errorf("latest_metrics = %v, want %v", got, want)
		}
		items := e.do("GET", "/api/v1/servers", owner.access, nil).want(200).json()["items"].([]any)
		if got := items[0].(obj)["latest_metrics"]; !reflect.DeepEqual(got, want) {
			t.Errorf("latest_metrics in the list = %v, want %v", got, want)
		}
	}

	e.heartbeat(key).want(200)
	want(nil) // paired, but no sample yet

	now := e.clk.Now()
	noSensor := sample(now, 34)
	noSensor["temp_c"] = nil
	e.sendMetrics(key, noSensor).wantCounts(1, 0)
	want(obj{"ts": "2026-01-31T12:00:00Z", "cpu_pct": 34.0, "mem_pct": 61.2, "disk_pct": 72.0, "temp_c": nil})

	e.clk.Advance(30 * time.Second)
	e.sendMetrics(key, sample(now.Add(30*time.Second), 35)).wantCounts(1, 0)
	newest := obj{"ts": "2026-01-31T12:00:30Z", "cpu_pct": 35.0, "mem_pct": 61.2, "disk_pct": 72.0, "temp_c": 54.5}
	want(newest)
	e.sendMetrics(key, sample(now.Add(-10*time.Minute), 99)).wantCounts(1, 0) // a late one
	want(newest)

	// The last known values stay while the server is offline and after its agent is gone.
	e.clk.Advance(10 * time.Minute)
	if err := e.agents.MarkSilentOffline(context.Background()); err != nil {
		t.Fatal(err)
	}
	if v := e.serverJSON(owner, id); v["status"] != "offline" {
		t.Errorf("status = %v", v["status"])
	}
	want(newest)
	e.revoke(owner, id).want(200)
	want(newest)
}

// rollups returns the hourly rows of a server.
func (e *env) rollups(serverID string) []any {
	e.t.Helper()
	var raw []byte
	e.query(&raw, `SELECT coalesce(jsonb_agg(jsonb_build_array(to_char(bucket_start AT TIME ZONE 'UTC', 'DD HH24:MI:SS'),
			sample_count, cpu_avg, cpu_max, mem_avg, mem_max, disk_max, temp_max) ORDER BY bucket_start), '[]')
		FROM metric_rollups WHERE server_id = $1`, serverID)
	var rows []any
	if err := json.Unmarshal(raw, &rows); err != nil {
		e.t.Fatal(err)
	}
	return rows
}

func (e *env) wantRollups(serverID string, want ...any) {
	e.t.Helper()
	if got := e.rollups(serverID); !reflect.DeepEqual(got, list(want...)) {
		e.t.Errorf("rollups =\n%v, want\n%v", got, want)
	}
}

func TestRollUp(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id, other, silent := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer"), e.createServer(owner, "Sessiz")
	key := e.pairedAgent(owner, id)
	e.rollUp() // nothing to do
	e.clk.Advance(47*time.Minute + 10*time.Second)
	at := func(hour, minute int) time.Time { return time.Date(2026, 1, 31, hour, minute, 0, 0, time.UTC) }

	// At 12:47 the last three hours began at 9:47. That hour is computed as a whole.
	e.storeSample(id, at(9, 0).Add(-time.Millisecond), 99, 99, 99, 99.0)
	e.storeSample(id, at(9, 0), 10, 20, 30, 40.0)
	e.storeSample(id, at(9, 50), 20, 60, 31, nil)
	e.storeSample(id, at(10, 0).Add(-time.Millisecond), 60, 40, 29, 41.5)
	e.storeSample(id, at(10, 5), 1, 1, 1, nil)
	e.storeSample(id, at(11, 0), 50, 50, 50, nil)
	e.storeSample(id, at(12, 47), 10, 10, 10, 10.0)
	e.storeSample(other, at(9, 0), 77, 77, 77, 77.0)
	e.storeRollup(silent, at(11, 0), 5)
	nine := list("31 09:00:00", 3.0, 30.0, 60.0, 40.0, 60.0, 31.0, 41.5)
	ten := list("31 10:00:00", 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, nil)
	for range 2 { // running again changes nothing
		e.rollUp()
		e.wantRollups(id, nine, ten,
			list("31 11:00:00", 1.0, 50.0, 50.0, 50.0, 50.0, 50.0, nil),
			list("31 12:00:00", 1.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0))
		e.wantRollups(other, list("31 09:00:00", 1.0, 77.0, 77.0, 77.0, 77.0, 77.0, 77.0))
		e.wantRollups(silent, list("31 11:00:00", 120.0, 5.0, 5.0, 5.0, 5.0, 5.0, nil))
	}

	// Samples that arrive as late as possible get into the row of their hour.
	e.clk.Set(at(13, 0).Add(-time.Second))
	late := sample(at(12, 0).Add(-time.Second), 70)
	late["mem_pct"], late["disk_pct"] = 100, 90
	e.sendMetrics(key, late).wantCounts(1, 0)
	e.clk.Advance(5 * time.Minute)
	e.rollUp()
	e.wantRollups(id, nine, ten,
		list("31 11:00:00", 2.0, 60.0, 70.0, 75.0, 100.0, 90.0, 54.5),
		list("31 12:00:00", 1.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0))
}

func TestRollUpsOfOtherServersGoOn(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	var ids []string
	for range 3 {
		id := e.createServer(owner, "Ev")
		e.storeSample(id, e.clk.Now(), 34, 61, 72, nil)
		ids = append(ids, id)
	}
	slices.Sort(ids) // the job goes through them in this order
	e.exec(`ALTER TABLE metric_rollups ADD CONSTRAINT broken CHECK (server_id <> '` + ids[0] + `')`)

	// The first server fails and the second one is deleted while the job waits for it.
	r := e.raceBehind(`DELETE FROM servers WHERE id = $1 RETURNING pg_backend_pid()`, list(ids[1]), func() response {
		return response{body: fmt.Append(nil, e.metrics.RollUp(context.Background()))}
	})[0]
	if err := string(r.body); strings.Count(err, "roll up metrics") != 1 || !strings.Contains(err, "broken") {
		t.Errorf("err = %s, want only the one of the first server", err)
	}
	if n := e.count(`SELECT count(*) FROM metric_rollups WHERE server_id = $1`, ids[2]); n != 1 {
		t.Error("the last server was not rolled up")
	}
}

func point(ts string, cpuAvg, cpuMax, memAvg, memMax, diskMax float64, tempMax any) obj {
	return obj{"ts": ts, "cpu_avg": cpuAvg, "cpu_max": cpuMax, "mem_avg": memAvg, "mem_max": memMax, "disk_max": diskMax, "temp_max": tempMax}
}

func TestMetricsChart(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	e.clk.Advance(47*time.Minute + 10*time.Second)
	owner := e.registerVerified("a@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	at := func(day, hour, minute, second int) time.Time {
		return time.Date(2026, 1, day, hour, minute, second, 0, time.UTC)
	}

	for r, seconds := range map[string]float64{"1h": 30, "24h": 300, "7d": 3600} {
		if got := e.chart(owner, id, r); !reflect.DeepEqual(got, obj{"range": r, "bucket_seconds": seconds, "points": list()}) {
			t.Errorf("empty %s = %v", r, got)
		}
	}

	e.storeSample(id, at(30, 12, 44, 59), 99, 99, 99, 99.0) // before the first bucket of 24h
	e.storeSample(id, at(30, 12, 45, 0), 1, 2, 3, 4.0)
	e.storeSample(id, at(31, 11, 46, 59), 5, 6, 7, nil) // before the first bucket of 1h
	e.storeSample(id, at(31, 11, 47, 0), 7, 8, 9, nil)
	e.storeSample(id, at(31, 12, 0, 5), 10, 40, 70, nil)
	e.storeSample(id, at(31, 12, 0, 29), 20, 60, 71, 50.5)
	e.storeSample(id, at(31, 12, 0, 30), 60, 80, 60, 45.0)
	e.storeSample(id, at(31, 12, 47, 40), 11, 12, 13, 14.0) // from a clock that is a little ahead
	e.storeSample(other, at(31, 12, 30, 0), 88, 88, 88, 88.0)

	// A chart of a week does not read the samples of hours that are over, nor the row of
	// this hour, which may be out of date.
	e.storeRollup(id, at(24, 11, 0, 0), 99) // before the first bucket
	e.storeRollup(id, at(24, 12, 0, 0), 21)
	e.storeRollup(id, at(31, 11, 0, 0), 22)
	e.storeRollup(id, at(31, 12, 0, 0), 99)
	e.storeRollup(other, at(30, 12, 0, 0), 88)

	for r, want := range map[string]obj{
		"1h": {"range": "1h", "bucket_seconds": 30.0, "points": list(
			point("2026-01-31T11:47:00Z", 7, 7, 8, 8, 9, nil),
			point("2026-01-31T12:00:00Z", 15, 20, 50, 60, 71, 50.5),
			point("2026-01-31T12:00:30Z", 60, 60, 80, 80, 60, 45.0),
			point("2026-01-31T12:47:30Z", 11, 11, 12, 12, 13, 14.0))},
		"24h": {"range": "24h", "bucket_seconds": 300.0, "points": list(
			point("2026-01-30T12:45:00Z", 1, 1, 2, 2, 3, 4.0),
			point("2026-01-31T11:45:00Z", 6, 7, 7, 8, 9, nil),
			point("2026-01-31T12:00:00Z", 30, 60, 60, 80, 71, 50.5),
			point("2026-01-31T12:45:00Z", 11, 11, 12, 12, 13, 14.0))},
		"7d": {"range": "7d", "bucket_seconds": 3600.0, "points": list(
			point("2026-01-24T12:00:00Z", 21, 21, 21, 21, 21, nil),
			point("2026-01-31T11:00:00Z", 22, 22, 22, 22, 22, nil),
			point("2026-01-31T12:00:00Z", 25.25, 60, 48, 80, 71, 50.5))},
	} {
		if got := e.chart(owner, id, r); !reflect.DeepEqual(got, want) {
			t.Errorf("%s =\n%v, want\n%v", r, got, want)
		}
	}

	path := "/api/v1/servers/" + id + "/metrics"
	for _, query := range []string{"", "?range=", "?range=30d", "?range=1H"} {
		e.do("GET", path+query, owner.access, nil).wantError(400, "bad_request")
	}
	e.do("GET", "/api/v1/servers/nope/metrics?range=1h", owner.access, nil).wantError(400, "bad_request")
}

// However many samples there are, a chart has at most one point per bucket.
func TestChartsAreThinnedOut(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.clk.Advance(10 * time.Second)
	now := e.clk.Now()
	e.exec(`INSERT INTO metric_samples (server_id, ts, cpu_pct, mem_pct, disk_pct, net_rx_bps, net_tx_bps)
		SELECT $1, ts, 50, 50, 50, 1, 1 FROM generate_series($2::timestamptz - interval '26 hours', $2, interval '7 seconds') ts`, id, now)
	e.exec(`INSERT INTO metric_rollups (server_id, bucket_start, sample_count, cpu_avg, cpu_max, mem_avg, mem_max, disk_max)
		SELECT $1, date_trunc('hour', ts), 1, 50, 50, 50, 50, 50 FROM generate_series($2::timestamptz - interval '8 days', $2, interval '1 hour') ts`, id, now)

	for r, want := range map[string]struct {
		points int
		step   time.Duration
	}{"1h": {121, 30 * time.Second}, "24h": {289, 5 * time.Minute}, "7d": {169, time.Hour}} {
		points := e.chart(owner, id, r)["points"].([]any)
		if len(points) != want.points {
			t.Errorf("%s has %d points, want %d", r, len(points), want.points)
		}
		start := now.Truncate(want.step).Add(-time.Duration(want.points-1) * want.step)
		for i, p := range points {
			if ts := p.(obj)["ts"]; ts != start.Add(time.Duration(i)*want.step).Format(time.RFC3339) {
				t.Errorf("%s: point %d is at %v", r, i, ts)
				break
			}
		}
	}
}
