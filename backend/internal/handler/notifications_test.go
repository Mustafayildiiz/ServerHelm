package handler_test

import (
	"context"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
)

const preferencePath = "/api/v1/me/notification-preferences"

// preference returns a valid preference as the app sends it.
func preference() obj {
	return obj{
		"push_enabled": true, "alert_kinds": list("cpu", "mem", "disk", "temp", "agent_offline", "service_down"),
		"quiet_start": nil, "quiet_end": nil, "timezone": "Europe/Istanbul",
	}
}

// quietPreference returns a preference with quiet hours.
func quietPreference(start, end, timezone string) obj {
	p := preference()
	p["quiet_start"], p["quiet_end"], p["timezone"] = start, end, timezone
	return p
}

// notification adds a notification about an alert, or about none if alertID is "".
func (e *env) notification(userID, alertID, title string) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO notifications (id, user_id, alert_id, title, body, created_at) VALUES ($1, $2, nullif($3, '')::uuid, $4, 'Ev', $5)`,
		id, userID, alertID, title, e.clk.Now())
	return id
}

func TestNotifications(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	viewer := e.registerVerified("b@serverhelm.test")
	home, office := e.createServer(owner, "Ev"), e.createServer(owner, "Ofis")
	e.addMember(home, viewer, "viewer")
	e.addMember(office, viewer, "viewer")

	const path = "/api/v1/notifications"
	get := func(by session, query string) (titles []string, unread float64, page obj) {
		page = e.do("GET", path+query, by.access, nil).want(200).json()
		for _, item := range page["items"].([]any) {
			titles = append(titles, item.(obj)["title"].(string))
		}
		return titles, page["unread_count"].(float64), page
	}
	want := func(by session, unread float64, titles ...string) {
		t.Helper()
		if got, n, _ := get(by, ""); !slices.Equal(got, titles) || n != unread {
			t.Errorf("notifications = %v with %v unread, want %v with %v", got, n, titles, unread)
		}
	}
	want(viewer, 0)

	alert := e.alert(home, "open")
	oldest := e.notification(viewer.userID, alert, "1")
	createdAt := e.clk.Now().Format(time.RFC3339)
	e.clk.Advance(time.Minute)
	atOffice := e.notification(viewer.userID, e.alert(office, "open"), "2")
	e.clk.Advance(time.Minute)
	e.notification(viewer.userID, "", "3")
	e.notification(owner.userID, alert, "other")
	want(viewer, 3, "3", "2", "1")
	want(owner, 1, "other")

	// Reading counts once, and only for the reader's own.
	e.do("POST", path+"/"+oldest+"/read", owner.access, nil).wantError(404, "not_found")
	e.do("POST", path+"/"+uuid.NewString()+"/read", viewer.access, nil).wantError(404, "not_found")
	e.do("POST", path+"/nope/read", viewer.access, nil).wantError(400, "bad_request")
	want(viewer, 3, "3", "2", "1")
	readAt := e.clk.Now().Format(time.RFC3339)
	e.do("POST", path+"/"+oldest+"/read", viewer.access, nil).want(204)
	e.clk.Advance(time.Minute)
	e.do("POST", path+"/"+oldest+"/read", viewer.access, nil).want(204)
	want(viewer, 2, "3", "2", "1")
	_, _, page := get(viewer, "")
	if got, want := page["items"].([]any)[2], any(obj{
		"id": oldest, "alert_id": alert, "title": "1", "body": "Ev", "read_at": readAt, "created_at": createdAt,
	}); !reflect.DeepEqual(got, want) {
		t.Errorf("notification = %v, want %v", got, want)
	}

	// unread_count is about all of them, not about the page.
	titles, unread, page := get(viewer, "?limit=2")
	if !slices.Equal(titles, []string{"3", "2"}) || unread != 2 {
		t.Errorf("first page = %v with %v unread", titles, unread)
	}
	cursor, _ := page["next_cursor"].(string)
	titles, unread, page = get(viewer, "?limit=2&cursor="+cursor)
	if !slices.Equal(titles, []string{"1"}) || unread != 2 || page["next_cursor"] != nil {
		t.Errorf("second page = %v with %v unread, next_cursor %v", titles, unread, page["next_cursor"])
	}
	e.do("GET", path+"?cursor=nope", viewer.access, nil).wantError(400, "bad_request")

	// Who leaves a server is done with its alerts, also after it is gone. Whoever stayed
	// keeps what they were told.
	var officeAlert string
	e.query(&officeAlert, `SELECT alert_id::text FROM notifications WHERE id = $1`, atOffice)
	e.notification(owner.userID, officeAlert, "office")
	e.do("DELETE", "/api/v1/servers/"+office+"/members/"+viewer.userID, owner.access, nil).want(204)
	want(viewer, 1, "3", "1")
	e.do("POST", path+"/"+atOffice+"/read", viewer.access, nil).wantError(404, "not_found")
	e.do("DELETE", "/api/v1/servers/"+office, owner.access, nil).want(204)
	want(viewer, 1, "3", "1")
	want(owner, 2, "office", "other")

	e.do("POST", path+"/read-all", viewer.access, nil).want(204)
	want(viewer, 0, "3", "1")
	want(owner, 2, "office", "other")
	if n := e.count(`SELECT count(*) FROM notifications WHERE id = $1 AND read_at = $2`, oldest, readAt); n != 1 {
		t.Error("read-all changed when a notification was read")
	}
}

func TestNotificationPreferences(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	viewer := e.registerVerified("b@serverhelm.test")
	home, office := e.createServer(owner, "Ev"), e.createServer(owner, "Ofis")
	e.addMember(home, viewer, "viewer")
	want := func(by session, general obj, servers ...any) {
		t.Helper()
		if got, want := e.do("GET", preferencePath, by.access, nil).want(200).json(), (obj{"general": general, "servers": list(servers...)}); !reflect.DeepEqual(got, want) {
			t.Errorf("preferences =\n%v, want\n%v", got, want)
		}
	}
	forServer := func(id, name string, p obj) obj {
		out := obj{"server_id": id, "server_name": name}
		for key, value := range p {
			out[key] = value
		}
		return out
	}
	want(viewer, preference())

	// The answer is what was saved: each kind once, in one order, and full times.
	general := quietPreference("23:30", "7:00", "America/New_York")
	general["alert_kinds"], general["push_enabled"] = list("disk", "cpu", "disk"), false
	saved := e.do("PUT", preferencePath, viewer.access, general).want(200).json()
	general["alert_kinds"], general["quiet_end"] = list("cpu", "disk"), "07:00"
	if !reflect.DeepEqual(saved, general) {
		t.Errorf("saved preference = %v, want %v", saved, general)
	}
	want(viewer, general)
	want(owner, preference())

	nothing := preference()
	nothing["alert_kinds"], nothing["quiet_start"], nothing["quiet_end"] = list(), "", ""
	saved = e.do("PUT", preferencePath+"/servers/"+home, viewer.access, nothing).want(200).json()
	nothing["quiet_start"], nothing["quiet_end"] = nil, nil
	if !reflect.DeepEqual(saved, nothing) {
		t.Errorf("saved preference = %v, want %v", saved, nothing)
	}
	want(viewer, general, forServer(home, "Ev", nothing))
	other := quietPreference("22:00", "06:00", "UTC")
	e.do("PUT", preferencePath+"/servers/"+home, viewer.access, other).want(200)
	want(viewer, general, forServer(home, "Ev", other))

	// Deleting it brings the general one back. There may be none to delete.
	e.do("PUT", preferencePath+"/servers/"+home, owner.access, preference()).want(200)
	e.do("PUT", preferencePath+"/servers/"+office, owner.access, preference()).want(200)
	for range 2 {
		e.do("DELETE", preferencePath+"/servers/"+home, viewer.access, nil).want(204)
	}
	want(viewer, general)
	want(owner, preference(), forServer(home, "Ev", preference()), forServer(office, "Ofis", preference()))

	// Nothing stays of a member who leaves, even if they save at the same moment.
	answers := e.race(home, func() response {
		return e.doFrom("192.0.2.56", "DELETE", "/api/v1/servers/"+home+"/members/"+viewer.userID, owner.access, nil)
	}, func() response {
		return e.doFrom("192.0.2.57", "PUT", preferencePath+"/servers/"+home, viewer.access, preference())
	})
	answers[0].want(204)
	answers[1].wantError(404, "not_found")
	if n := e.count(`SELECT count(*) FROM notification_preferences WHERE user_id = $1 AND server_id IS NOT NULL`, viewer.userID); n != 0 {
		t.Error("a preference was saved for a server without the member")
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE action LIKE '%preference%'`); n != 0 {
		t.Error("a personal preference was audited")
	}
}

func TestNotificationPreferenceInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	server := e.createServer(owner, "Ev")
	const (
		invalid  = "Geçersiz değer."
		together = "Sessiz saatin başlangıcı ve bitişi birlikte girilmeli."
		same     = "Başlangıç ve bitiş saati aynı olamaz."
	)
	with := func(name string, value any) obj {
		p := preference()
		p[name] = value
		return p
	}
	for name, c := range map[string]struct {
		body   obj
		fields obj
	}{
		"empty":                 {obj{}, obj{"push_enabled": invalid, "alert_kinds": invalid}},
		"unknown kind":          {with("alert_kinds", list("cpu", "load")), obj{"alert_kinds": invalid}},
		"no kinds":              {with("alert_kinds", nil), obj{"alert_kinds": invalid}},
		"unknown time zone":     {with("timezone", "Europe/Nowhere"), obj{"timezone": invalid}},
		"no time zone":          {with("timezone", ""), obj{"timezone": invalid}},
		"zone of the server":    {with("timezone", "Local"), obj{"timezone": invalid}},
		"file instead of zone":  {with("timezone", "../etc/passwd"), obj{"timezone": invalid}},
		"start without end":     {with("quiet_start", "23:00"), obj{"quiet_start": together}},
		"end without start":     {with("quiet_end", "07:00"), obj{"quiet_start": together}},
		"no quiet time at all":  {quietPreference("23:00", "23:00", "UTC"), obj{"quiet_start": same}},
		"impossible start":      {quietPreference("24:00", "07:00", "UTC"), obj{"quiet_start": invalid}},
		"impossible end":        {quietPreference("23:00", "7", "UTC"), obj{"quiet_end": invalid}},
		"seconds in quiet time": {quietPreference("23:00:00", "07:00", "UTC"), obj{"quiet_start": invalid}},
	} {
		t.Run(name, func(t *testing.T) {
			for _, path := range []string{preferencePath, preferencePath + "/servers/" + server} {
				r := e.do("PUT", path, owner.access, c.body)
				r.t = t
				if got := r.fields(); !reflect.DeepEqual(got, c.fields) {
					t.Errorf("fields = %v, want %v", got, c.fields)
				}
			}
		})
	}
	e.do("PUT", preferencePath, owner.access, obj{"push_enabled": "yes"}).wantError(400, "bad_request")
	e.do("PUT", preferencePath+"/servers/nope", owner.access, preference()).wantError(400, "bad_request")
	e.do("DELETE", preferencePath+"/servers/nope", owner.access, nil).wantError(400, "bad_request")
	if n := e.count(`SELECT count(*) FROM notification_preferences`); n != 0 {
		t.Error("a rejected preference was saved")
	}
}

// offlineAlert opens an agent_offline alert at a given time and returns the push status
// of the notification that each user got. It forgets the alert before.
func (e *env) offlineAlert(serverID string, at time.Time) map[string]string {
	e.t.Helper()
	e.exec(`DELETE FROM notifications`)
	e.exec(`DELETE FROM alerts`)
	e.exec(`UPDATE servers SET status = 'online', last_seen_at = $1 WHERE id = $2`, at.Add(-3*time.Minute), serverID)
	e.clk.Set(at)
	e.evaluate()
	rows, err := e.pool.Query(context.Background(), `SELECT user_id::text, push_status FROM notifications`)
	if err != nil {
		e.t.Fatal(err)
	}
	defer rows.Close()
	out := map[string]string{}
	for rows.Next() {
		var user, status string
		if err := rows.Scan(&user, &status); err != nil {
			e.t.Fatal(err)
		}
		if out[user] != "" {
			e.t.Errorf("user %s got two notifications", user)
		}
		out[user] = status
	}
	if err := rows.Err(); err != nil {
		e.t.Fatal(err)
	}
	return out
}

func TestAlertRecipients(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	server := e.createServer(owner, "Ev")
	other := e.createServer(owner, "Ofis")
	outsider := e.registerVerified("outsider@serverhelm.test")
	e.addMember(other, outsider, "viewer")

	off := preference()
	off["push_enabled"] = false
	without := preference()
	without["alert_kinds"] = list("cpu", "mem", "disk", "temp", "service_down")
	users := map[string]string{owner.userID: "owner", outsider.userID: "outsider"}
	member := func(name string, general, forServer, forOther obj) session {
		s := e.registerVerified(strings.ReplaceAll(name, " ", "-") + "@serverhelm.test")
		users[s.userID] = name
		e.addMember(server, s, "viewer")
		e.addMember(other, s, "viewer")
		for path, p := range map[string]obj{"": general, "/servers/" + server: forServer, "/servers/" + other: forOther} {
			if p != nil {
				e.do("PUT", preferencePath+path, s.access, p).want(200)
			}
		}
		return s
	}
	member("no preference", nil, nil, nil)
	member("push off", off, nil, nil)
	member("kind off", without, nil, nil)
	member("off but on here", off, preference(), nil)
	member("on but off here", preference(), off, nil)
	member("kind off here", preference(), without, nil)
	member("kind on here", without, preference(), nil)
	member("off elsewhere", nil, nil, without)
	member("quiet but not here", quietPreference("00:00", "23:59", "UTC"), preference(), nil)
	disabled := member("disabled", nil, nil, nil)
	e.exec(`UPDATE users SET status = 'disabled' WHERE id = $1`, disabled.userID)
	left := member("left", nil, nil, nil)
	e.do("DELETE", "/api/v1/servers/"+server+"/members/"+left.userID, owner.access, nil).want(204)

	got := map[string]string{}
	for user, status := range e.offlineAlert(server, e.clk.Now()) {
		got[users[user]] = status
	}
	if want := map[string]string{
		"owner": "pending", "no preference": "pending", "push off": "skipped", "off but on here": "pending",
		"on but off here": "skipped", "kind on here": "pending", "off elsewhere": "pending", "quiet but not here": "pending",
	}; !reflect.DeepEqual(got, want) {
		t.Errorf("notifications =\n%v, want\n%v", got, want)
	}
}

func TestQuietHours(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	server := e.createServer(owner, "Ev")
	for _, c := range []struct {
		start, end, timezone string
		quiet, loud          []string // UTC
	}{
		{
			"23:00", "07:00", "Europe/Istanbul", // three hours ahead
			[]string{"2026-01-31T20:00:00Z", "2026-01-31T21:30:00Z", "2026-02-01T03:59:59Z"},
			[]string{"2026-01-31T19:59:59Z", "2026-02-01T04:00:00Z", "2026-01-31T12:00:00Z"},
		},
		{
			"12:00", "13:00", "America/New_York", // five hours behind
			[]string{"2026-01-31T17:00:00Z", "2026-01-31T17:59:00Z"},
			[]string{"2026-01-31T16:59:00Z", "2026-01-31T18:00:00Z", "2026-01-31T12:30:00Z"},
		},
		{
			"23:00", "07:00", "Europe/Berlin", // summer time starts on 29 March at 01:00 UTC
			[]string{"2026-03-28T05:30:00Z", "2026-03-28T22:00:00Z", "2026-03-29T04:59:00Z", "2026-03-29T21:00:00Z"},
			[]string{"2026-03-28T06:00:00Z", "2026-03-28T21:59:00Z", "2026-03-29T05:00:00Z", "2026-03-29T05:30:00Z"},
		},
		{
			"02:00", "03:00", "Europe/Berlin", // this hour comes twice on 25 October
			[]string{"2026-10-25T00:30:00Z", "2026-10-25T01:30:00Z"},
			[]string{"2026-10-24T23:59:00Z", "2026-10-25T02:00:00Z"},
		},
	} {
		// The access token has long expired at these times, so this goes past the API.
		e.exec(`DELETE FROM notification_preferences`)
		e.exec(`INSERT INTO notification_preferences (user_id, quiet_start, quiet_end, timezone) VALUES ($1, $2, $3, $4)`, owner.userID, c.start, c.end, c.timezone)
		for want, times := range map[string][]string{"skipped": c.quiet, "pending": c.loud} {
			for _, text := range times {
				at, err := time.Parse(time.RFC3339, text)
				if err != nil {
					t.Fatal(err)
				}
				if got := e.offlineAlert(server, at)[owner.userID]; got != want {
					t.Errorf("%s-%s %s at %s: push is %q, want %q", c.start, c.end, c.timezone, text, got, want)
				}
			}
		}
	}
}

func TestDevices(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	first := e.registerVerified("a@serverhelm.test")
	second := e.registerVerified("b@serverhelm.test")
	register := func(by session, token string) response {
		return e.do("POST", "/api/v1/devices", by.access, obj{"fcm_token": token, "platform": "android"})
	}
	owner := func(token string) (user string) {
		e.query(&user, `SELECT user_id::text FROM device_tokens WHERE fcm_token = $1`, token)
		return user
	}
	register(first, "phone").want(204)
	register(first, "tablet").want(204)
	e.clk.Advance(time.Minute)
	register(first, "phone").want(204)
	if n := e.count(`SELECT count(*) FROM device_tokens WHERE user_id = $1 AND platform = 'android'`, first.userID); n != 2 {
		t.Errorf("%d devices, want 2", n)
	}
	if n := e.count(`SELECT count(*) FROM device_tokens WHERE last_used_at = $1 AND created_at < last_used_at`, e.clk.Now()); n != 1 {
		t.Error("using a phone again was not noted")
	}

	// Somebody else signs in on the phone. The first user can no longer sign it out.
	register(second, "phone").want(204)
	if owner("phone") != second.userID || owner("tablet") != first.userID {
		t.Error("the phone did not move to its new user")
	}
	e.do("POST", "/api/v1/auth/logout", "", obj{"refresh_token": first.refresh, "fcm_token": "phone"}).want(204)
	if owner("phone") != second.userID {
		t.Error("a user removed the phone of somebody else")
	}

	for field, body := range map[string]obj{
		"fcm_token": {"platform": "android"},
		"platform":  {"fcm_token": "phone", "platform": "ios"},
	} {
		e.do("POST", "/api/v1/devices", second.access, body).wantField(field)
	}
	for _, token := range []string{strings.Repeat("x", 2049), "a\x00b"} {
		register(second, token).wantField("fcm_token")
	}
	var long strings.Builder // does not compress, unlike a repeated letter
	for long.Len() < 2048 {
		long.WriteString(strings.ReplaceAll(uuid.NewString(), "-", ""))
	}
	register(second, long.String()[:2048]).want(204)
	if logs := e.logs.String(); strings.Contains(logs, "phone") || strings.Contains(logs, "tablet") {
		t.Error("a device token is in the log")
	}
}
