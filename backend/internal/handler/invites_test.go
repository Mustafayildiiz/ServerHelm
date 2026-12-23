package handler_test

import (
	"reflect"
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

type invite struct {
	id, code string
}

func (e *env) createInvite(by session, serverID, role string, maxUses int) invite {
	e.t.Helper()
	v := e.do("POST", "/api/v1/servers/"+serverID+"/invites", by.access, obj{"role": role, "expires_in_days": 7, "max_uses": maxUses}).want(201).json()
	return invite{id: v["id"].(string), code: v["code"].(string)}
}

// storedInvite adds a usable invite of the server's owner that nobody knows the code of.
func (e *env) storedInvite(serverID string) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO invite_links (id, server_id, role_id, code_hash, expires_at, max_uses, created_by)
		SELECT $1::uuid, s.id, r.id, $1::uuid::text, $3, 1, s.owner_id FROM servers s, roles r WHERE s.id = $2 AND r.name = 'viewer'`,
		id, serverID, e.clk.Now().Add(24*time.Hour))
	return id
}

func (e *env) preview(by session, code string) response {
	e.t.Helper()
	return e.do("POST", "/api/v1/invites/preview", by.access, obj{"code": code})
}

func (e *env) accept(by session, code string) response {
	e.t.Helper()
	return e.do("POST", "/api/v1/invites/accept", by.access, obj{"code": code})
}

func (e *env) usedCount(inviteID string) int {
	e.t.Helper()
	return e.count(`SELECT used_count FROM invite_links WHERE id = $1`, inviteID)
}

func TestInvite(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	guest := e.registerVerified("b@serverhelm.test")
	e.do("PATCH", "/api/v1/me", guest.access, obj{"display_name": "Zeynep Aras"}).want(200)
	id := e.createServer(owner, "Ev Sunucusu")
	invites := "/api/v1/servers/" + id + "/invites"
	e.clk.Advance(time.Second)

	r := e.doFrom("192.0.2.5", "POST", invites, owner.access, obj{"role": "operator", "expires_in_days": 30, "max_uses": 3}).want(201)
	v := r.json()
	inviteID, _ := v["id"].(string)
	code, _ := v["code"].(string)
	if !regexp.MustCompile(`^[2-9A-HJKMNP-Z]{4}-[2-9A-HJKMNP-Z]{4}-[2-9A-HJKMNP-Z]{4}$`).MatchString(code) {
		t.Errorf("code = %q", code)
	}
	if r.header.Get("Cache-Control") != "no-store" {
		t.Error("the code may be cached")
	}
	listed := obj{
		"id": inviteID, "role": "operator", "expires_at": "2026-03-02T12:00:01Z", "max_uses": 3.0, "used_count": 0.0,
		"created_by": obj{"id": owner.userID, "display_name": "Ahmet"}, "created_at": "2026-01-31T12:00:01Z",
	}
	created := obj{"code": code, "url": testBaseURL + "/davet/" + code}
	for key, value := range listed {
		created[key] = value
	}
	if !reflect.DeepEqual(v, created) {
		t.Errorf("invite =\n%v, want\n%v", v, created)
	}
	// The secret is never shown again.
	if got := e.do("GET", invites, owner.access, nil).want(200).json(); !reflect.DeepEqual(got, obj{"items": list(listed)}) {
		t.Errorf("invites = %v", got)
	}

	// People type codes in lower case, without dashes or with spaces around.
	raw := strings.ReplaceAll(code, "-", "")
	typed := " " + strings.ToLower(raw) + " "
	preview := obj{
		"server_name": "Ev Sunucusu", "role": "operator", "invited_by": obj{"id": owner.userID, "display_name": "Ahmet"},
		"expires_at": "2026-03-02T12:00:01Z", "already_member": false,
	}
	if got := e.preview(guest, typed).want(200).json(); !reflect.DeepEqual(got, preview) {
		t.Errorf("preview =\n%v, want\n%v", got, preview)
	}
	if e.usedCount(inviteID) != 0 || e.roleOf(id, guest.userID) != "" {
		t.Error("the preview used the invite")
	}

	e.clk.Advance(time.Second)
	joined := e.doFrom("192.0.2.6", "POST", "/api/v1/invites/accept", guest.access, obj{"code": typed}).want(200).json()
	if want := e.serverJSON(guest, id); !reflect.DeepEqual(joined, want) || joined["my_role"] != "operator" || joined["member_count"] != 2.0 {
		t.Errorf("accept = %v, want %v", joined, want)
	}
	if n := e.count(`SELECT count(*) FROM server_members m JOIN roles r ON r.id = m.role_id
		WHERE m.server_id = $1 AND m.user_id = $2 AND r.name = 'operator' AND m.invited_by = $3 AND m.created_at = $4`,
		id, guest.userID, owner.userID, e.clk.Now()); n != 1 {
		t.Error("the membership is wrong")
	}
	if n := e.count(`SELECT count(*) FROM service_permissions`); n != 0 {
		t.Error("a new operator already has service permissions")
	}

	// Members see that they are, and accepting again does not cost a use.
	preview["already_member"] = true
	if got := e.preview(guest, code).want(200).json(); !reflect.DeepEqual(got, preview) {
		t.Errorf("preview as a member = %v", got)
	}
	for _, member := range []session{guest, owner} {
		e.accept(member, code).wantError(409, "already_member")
	}
	listed["used_count"] = 1.0
	if got := e.do("GET", invites, owner.access, nil).want(200).json(); !reflect.DeepEqual(got, obj{"items": list(listed)}) {
		t.Errorf("invites after one use = %v", got)
	}

	want := []auditRow{
		{Actor: &owner.userID, Server: &id, Target: &inviteID, Action: "invite.created", Result: "success", Type: "invite", IP: "192.0.2.5",
			Metadata: obj{"role": "operator", "expires_at": "2026-03-02T12:00:01Z", "max_uses": 3.0}, CreatedAt: e.clk.Now().Add(-time.Second)},
		{Actor: &guest.userID, Server: &id, Target: &guest.userID, Action: "member.joined", Result: "success", Type: "member", IP: "192.0.2.6",
			Metadata: obj{"member_name": "Zeynep Aras", "role": "operator"}, CreatedAt: e.clk.Now()},
	}
	if rows := e.auditRows("action <> 'server.created'"); !reflect.DeepEqual(rows, want) {
		t.Errorf("audit = %+v", rows)
	}

	// The code is stored only as a peppered hash and appears nowhere else.
	if n := e.count(`SELECT count(*) FROM invite_links WHERE code_hash IN ($1, $2, $3, $4)`, code, raw, token.Hash(code), token.Hash(raw)); n != 0 {
		t.Error("the code is stored in plain text or without the pepper")
	}
	var audited string
	e.query(&audited, `SELECT string_agg(metadata::text, ' ') FROM audit_logs`)
	for _, secret := range []string{code, raw, strings.ToLower(raw)} {
		if strings.Contains(e.logs.String(), secret) || strings.Contains(audited, secret) {
			t.Errorf("%q was logged or audited", secret)
		}
	}
}

// The link in an invite opens a page that works for every code alike.
func TestInviteLink(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	v := e.do("POST", "/api/v1/servers/"+e.createServer(owner, "Gizli Sunucu")+"/invites", owner.access, obj{"role": "viewer"}).want(201).json()
	code, link := v["code"].(string), v["url"].(string)

	page := string(e.do("GET", strings.TrimPrefix(link, testBaseURL), "", nil).want(200).body)
	if !strings.Contains(page, "<code>"+code+"</code>") || strings.Contains(page, "Gizli") {
		t.Errorf("page = %s", page)
	}
	unknown := string(e.do("GET", "/davet/2222-2222-2222", "", nil).want(200).body)
	if unknown != strings.ReplaceAll(page, code, "2222-2222-2222") {
		t.Errorf("the page tells a valid code from an unknown one: %s", unknown)
	}
	if strings.Contains(e.logs.String(), code) {
		t.Error("the code was logged")
	}
}

func TestCreateInviteInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	path := "/api/v1/servers/" + id + "/invites"

	for _, tt := range []struct {
		field string
		value any
	}{
		{"role", "root"}, {"role", ""}, {"role", nil},
		{"expires_in_days", 0}, {"expires_in_days", 2}, {"expires_in_days", 31}, {"expires_in_days", -7},
		{"max_uses", 0}, {"max_uses", 51}, {"max_uses", -1},
	} {
		body := obj{"role": "viewer", "expires_in_days": 7, "max_uses": 1}
		body[tt.field] = tt.value
		e.do("POST", path, owner.access, body).wantField(tt.field)
	}
	for _, body := range []any{nil, "text", obj{"role": "viewer", "max_uses": "3"}, obj{"role": "viewer", "expires_in_days": 1.5}} {
		e.do("POST", path, owner.access, body).wantError(400, "bad_request")
	}
	e.do("POST", "/api/v1/servers/nope/invites", owner.access, obj{"role": "viewer"}).wantError(400, "bad_request")
	e.do("GET", "/api/v1/servers/nope/invites", owner.access, nil).wantError(400, "bad_request")
	e.do("DELETE", path+"/nope", owner.access, nil).wantError(400, "bad_request")
	if n := e.count(`SELECT count(*) FROM invite_links`); n != 0 {
		t.Error("a rejected request created an invite")
	}

	for _, days := range []int{1, 7, 30} {
		v := e.do("POST", path, owner.access, obj{"role": "viewer", "expires_in_days": days, "max_uses": 50}).want(201).json()
		if v["expires_at"] != e.clk.Now().AddDate(0, 0, days).Format(time.RFC3339) || v["max_uses"] != 50.0 {
			t.Errorf("%d days = %v", days, v)
		}
	}
	if v := e.do("POST", path, owner.access, obj{"role": "viewer"}).want(201).json(); v["expires_at"] != "2026-02-07T12:00:00Z" || v["max_uses"] != 1.0 {
		t.Errorf("defaults = %v", v)
	}
}

func TestUnusableInvites(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	guest := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	usable, revoked := e.createInvite(owner, id, "viewer", 1), e.createInvite(owner, id, "viewer", 1)
	expired, exhausted := e.createInvite(owner, id, "viewer", 2), e.createInvite(owner, id, "viewer", 2)
	revokedToo, expiredToo := e.createInvite(owner, id, "viewer", 1), e.createInvite(owner, id, "viewer", 1)
	now := e.clk.Now()
	e.exec(`UPDATE invite_links SET revoked_at = $1 WHERE id IN ($2, $3)`, now, revoked.id, revokedToo.id)
	e.exec(`UPDATE invite_links SET expires_at = $1 WHERE id IN ($2, $3, $4)`, now, expired.id, revokedToo.id, expiredToo.id)
	e.exec(`UPDATE invite_links SET used_count = max_uses WHERE id IN ($1, $2, $3)`, exhausted.id, revokedToo.id, expiredToo.id)

	for _, tt := range []struct {
		name, code, want string
		status           int
	}{
		{"unknown", "2222-2222-2222", "invite_not_found", 404},
		{"empty", "", "invite_not_found", 404},
		{"part", usable.code[:9], "invite_not_found", 404},
		{"too long", usable.code + "2", "invite_not_found", 404},
		{"odd characters", "a\x00'; --", "invite_not_found", 404},
		{"revoked", revoked.code, "invite_revoked", 410},
		{"expired", expired.code, "invite_expired", 410},
		{"exhausted", exhausted.code, "invite_exhausted", 410},
		{"revoked, expired and exhausted", revokedToo.code, "invite_revoked", 410},
		{"expired and exhausted", expiredToo.code, "invite_expired", 410},
	} {
		e.clk.Advance(time.Minute / 5) // stay below the limit for codes
		e.preview(guest, tt.code).wantError(tt.status, tt.want)
		if got := e.accept(guest, tt.code); got.status != tt.status {
			t.Errorf("accept of %s = %d %s", tt.name, got.status, got.body)
		} else {
			got.wantError(tt.status, tt.want)
		}
	}
	e.clk.Advance(time.Minute)
	for _, body := range []any{nil, "text", obj{"code": 5}} {
		e.do("POST", "/api/v1/invites/preview", guest.access, body).wantError(400, "bad_request")
		e.do("POST", "/api/v1/invites/accept", guest.access, body).wantError(400, "bad_request")
	}
	if e.roleOf(id, guest.userID) != "" || e.usedCount(expired.id) != 0 || e.usedCount(exhausted.id) != 2 {
		t.Error("an unusable invite was used")
	}

	items := e.do("GET", "/api/v1/servers/"+id+"/invites", owner.access, nil).want(200).json()["items"].([]any)
	if len(items) != 1 || items[0].(obj)["id"] != usable.id {
		t.Errorf("listed invites = %v, want only the usable one", items)
	}
	// It works until the last moment.
	e.exec(`UPDATE invite_links SET expires_at = $1 WHERE id = $2`, e.clk.Now().Add(time.Millisecond), usable.id)
	e.accept(guest, usable.code).want(200)
	if r := e.do("GET", "/api/v1/servers/"+id+"/invites", owner.access, nil).want(200); string(r.body) != "{\"items\":[]}\n" {
		t.Errorf("used up invite is still listed: %s", r.body)
	}
}

func TestListInvitesNewestFirst(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.addMember(id, admin, "admin")
	first := e.createInvite(owner, id, "admin", 1)
	e.clk.Advance(time.Second)
	second := e.createInvite(admin, id, "viewer", 1)
	e.createInvite(owner, e.createServer(owner, "Diğer"), "viewer", 1)

	// Both managers see every invite, also one that is above an admin's ceiling.
	for _, s := range []session{owner, admin} {
		items := e.do("GET", "/api/v1/servers/"+id+"/invites", s.access, nil).want(200).json()["items"].([]any)
		if len(items) != 2 || items[0].(obj)["id"] != second.id || items[1].(obj)["id"] != first.id {
			t.Errorf("invites = %v", items)
		}
	}
}

func TestRevokeInvite(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	guest := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	inv, kept := e.createInvite(owner, id, "viewer", 2), e.createInvite(owner, id, "viewer", 2)
	path := "/api/v1/servers/" + id + "/invites/"
	e.accept(guest, inv.code).want(200)
	e.clk.Advance(time.Second)

	if r := e.doFrom("192.0.2.7", "DELETE", path+inv.id, owner.access, nil).want(204); len(r.body) != 0 {
		t.Errorf("body = %s", r.body)
	}
	want := []auditRow{{
		Actor: &owner.userID, Server: &id, Target: &inv.id, Action: "invite.revoked", Result: "success", Type: "invite", IP: "192.0.2.7",
		Metadata: obj{"role": "viewer", "used_count": 1.0, "max_uses": 2.0}, CreatedAt: e.clk.Now(),
	}}
	revokedAt := e.clk.Now()
	e.clk.Advance(time.Second)

	// Invites that can no longer be used stay as they are.
	expired := e.createInvite(owner, id, "viewer", 1)
	e.exec(`UPDATE invite_links SET expires_at = $1 WHERE id = $2`, e.clk.Now(), expired.id)
	for _, ended := range []invite{inv, expired} {
		e.do("DELETE", path+ended.id, owner.access, nil).want(204)
	}
	if rows := e.auditRows("action = 'invite.revoked'"); !reflect.DeepEqual(rows, want) {
		t.Errorf("audit = %+v", rows)
	}
	if n := e.count(`SELECT count(*) FROM invite_links WHERE id = $1 AND revoked_at = $2`, inv.id, revokedAt); n != 1 {
		t.Error("the first revocation was overwritten")
	}
	e.preview(guest, inv.code).wantError(410, "invite_revoked")
	e.preview(guest, expired.code).wantError(410, "invite_expired")
	e.preview(guest, kept.code).want(200)

	// Whoever joined stays.
	if e.roleOf(id, guest.userID) != "viewer" {
		t.Error("revoking the invite removed a member")
	}
	e.do("DELETE", path+uuid.NewString(), owner.access, nil).wantError(404, "not_found")
}

func TestLastUseIsTakenOnce(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	first, second := e.registerVerified("b@serverhelm.test"), e.registerVerified("c@serverhelm.test")
	id := e.createServer(owner, "Ev")
	inv := e.createInvite(owner, id, "viewer", 2)
	e.accept(e.registerVerified("d@serverhelm.test"), inv.code).want(200)

	acceptFrom := func(s session, ip, code string) func() response {
		return func() response {
			return e.doFrom(ip, "POST", "/api/v1/invites/accept", s.access, obj{"code": code})
		}
	}
	answers := e.race(id, acceptFrom(first, "192.0.2.60", inv.code), acceptFrom(second, "192.0.2.61", inv.code))
	answers[0].want(200)
	answers[1].wantError(410, "invite_exhausted")
	if e.usedCount(inv.id) != 2 || e.roleOf(id, first.userID) != "viewer" || e.roleOf(id, second.userID) != "" {
		t.Error("the last use was taken twice")
	}

	// One person who taps twice, or holds two invites, joins once and uses one.
	left, right := e.createInvite(owner, id, "viewer", 5), e.createInvite(owner, id, "operator", 5)
	answers = e.race(id, acceptFrom(second, "192.0.2.60", left.code), acceptFrom(second, "192.0.2.61", right.code))
	answers[0].want(200)
	answers[1].wantError(409, "already_member")
	if e.usedCount(left.id) != 1 || e.usedCount(right.id) != 0 || e.roleOf(id, second.userID) != "viewer" {
		t.Error("one person used two invites")
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE action = 'member.joined'`); n != 3 {
		t.Errorf("%d recorded joins, want 3", n)
	}
}

// Without the lock in race the requests meet wherever they like.
func TestConcurrentAccepts(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	inv := e.createInvite(owner, id, "viewer", 2)
	var guests []session
	for _, name := range []string{"b", "c", "d", "f"} {
		guests = append(guests, e.registerVerified(name+"@serverhelm.test"))
	}
	answers := make(chan response, len(guests))
	for _, guest := range guests {
		go func() {
			answers <- e.doFrom("192.0.2.60", "POST", "/api/v1/invites/accept", guest.access, obj{"code": inv.code})
		}()
	}
	joined := 0
	for range guests {
		if r := e.answer(answers); r.status == 200 {
			joined++
		} else {
			r.wantError(410, "invite_exhausted")
		}
	}
	if joined != 2 || e.usedCount(inv.id) != 2 || e.count(`SELECT count(*) FROM server_members`) != 3 {
		t.Errorf("%d guests joined with 2 uses", joined)
	}
}

// An invite that ends while someone accepts it must not let them in.
func TestInviteEndsDuringAccept(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	guest := e.registerVerified("c@serverhelm.test")

	for _, tt := range []struct {
		name, method string
		path         func(serverID, inviteID string) string
		body         any
		status       int
		code         string
	}{
		{"inviter demoted", "PATCH", func(serverID, _ string) string { return memberPath(serverID, admin.userID) }, obj{"role": "operator"}, 410, "invite_revoked"},
		{"inviter removed", "DELETE", func(serverID, _ string) string { return memberPath(serverID, admin.userID) }, nil, 410, "invite_revoked"},
		{"invite revoked", "DELETE", func(serverID, inviteID string) string { return "/api/v1/servers/" + serverID + "/invites/" + inviteID }, nil, 410, "invite_revoked"},
		{"server deleted", "DELETE", func(serverID, _ string) string { return "/api/v1/servers/" + serverID }, nil, 404, "invite_not_found"},
	} {
		id := e.createServer(owner, "Ev")
		e.addMember(id, admin, "admin")
		inv := e.createInvite(admin, id, "viewer", 1)
		answers := e.race(id,
			func() response {
				return e.doFrom("192.0.2.60", tt.method, tt.path(id, inv.id), owner.access, tt.body)
			},
			func() response {
				return e.doFrom("192.0.2.61", "POST", "/api/v1/invites/accept", guest.access, obj{"code": inv.code})
			})
		if answers[0].status >= 300 {
			t.Fatalf("%s: %d %s", tt.name, answers[0].status, answers[0].body)
		}
		if answers[1].status != tt.status {
			t.Errorf("%s: accept = %d %s", tt.name, answers[1].status, answers[1].body)
		} else {
			answers[1].wantError(tt.status, tt.code)
		}
		if e.roleOf(id, guest.userID) != "" {
			t.Errorf("%s: the guest joined anyway", tt.name)
		}
	}
}

func TestInviteCodeRateLimit(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	guesser := e.registerVerified("b@serverhelm.test")
	inv := e.createInvite(owner, e.createServer(owner, "Ev"), "viewer", 1)
	for range 5 { // both routes count together
		e.preview(guesser, "2222-2222-2222").wantError(404, "invite_not_found")
		e.accept(guesser, "2222-2222-2222").wantError(404, "invite_not_found")
	}
	for _, r := range []response{e.preview(guesser, inv.code), e.accept(guesser, inv.code)} {
		r.wantError(429, "rate_limited")
		if r.header.Get("Retry-After") != "60" {
			t.Errorf("Retry-After = %q", r.header.Get("Retry-After"))
		}
	}
	e.preview(owner, inv.code).want(200)
	e.clk.Advance(time.Minute)
	e.accept(guesser, inv.code).want(200)
}
