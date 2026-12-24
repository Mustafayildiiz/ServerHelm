package handler_test

import (
	"context"
	"encoding/json"
	"errors"
	"reflect"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

func keys(v obj) []string {
	out := make([]string, 0, len(v))
	for k := range v {
		out = append(out, k)
	}
	slices.Sort(out)
	return out
}

func TestRegister(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	r := e.do("POST", "/api/v1/auth/register", "", obj{
		"display_name": "  Ahmet Demir ", "email": " Ahmet@ServerHelm.TEST ", "password": testPassword,
	}).want(201)

	v := r.json()
	if got := keys(v); !reflect.DeepEqual(got, []string{"access_expires_in", "access_token", "refresh_token", "user"}) {
		t.Errorf("AuthResponse keys = %v", got)
	}
	if v["access_expires_in"] != float64(900) {
		t.Errorf("access_expires_in = %v", v["access_expires_in"])
	}
	user := v["user"].(obj)
	if got := keys(user); !reflect.DeepEqual(got, []string{"created_at", "display_name", "email", "email_verified", "id"}) {
		t.Errorf("User keys = %v", got)
	}
	if user["email"] != "ahmet@serverhelm.test" || user["display_name"] != "Ahmet Demir" ||
		user["email_verified"] != false || user["created_at"] != "2026-01-31T12:00:00Z" {
		t.Errorf("user = %v", user)
	}

	// Only hashes are stored.
	s := r.session(201)
	code := e.mailedCode("ahmet@serverhelm.test")
	if n := e.count(`SELECT count(*) FROM refresh_tokens WHERE token_hash = $1`, token.Hash(s.refresh)); n != 1 {
		t.Error("refresh token hash not found")
	}
	if n := e.count(`SELECT count(*) FROM user_tokens WHERE token_hash IN ($1, $2)`, code, token.Hash(code)); n != 0 {
		t.Error("verification code stored in plain text or without the pepper")
	}

	e.do("POST", "/api/v1/auth/register", "", obj{
		"display_name": "X", "email": "AHMET@serverhelm.test", "password": testPassword,
	}).wantError(409, "email_taken")
}

func TestRegisterValidation(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	base := func(k string, v any) obj {
		b := obj{"display_name": "A", "email": "a@b.test", "password": testPassword}
		b[k] = v
		return b
	}
	for _, tt := range []struct {
		field string
		value any
	}{
		{"display_name", "   "}, {"display_name", strings.Repeat("ş", 81)}, {"display_name", "a\x00b"},
		{"email", "nope"}, {"email", ""},
		{"password", "123456789"}, {"password", strings.Repeat("x", 129)},
	} {
		e.do("POST", "/api/v1/auth/register", "", base(tt.field, tt.value)).wantField(tt.field)
	}
	if e.count(`SELECT count(*) FROM users`) != 0 || e.queue.pending() != 0 {
		t.Error("invalid registration had side effects")
	}
}

func TestRegisterSurvivesMailFailure(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	e.outbox.err = errors.New("smtp down")
	s := e.register("a@serverhelm.test")
	e.runBackground()
	e.do("GET", "/api/v1/me", s.access, nil).want(200)

	e.outbox.err = nil
	e.clk.Advance(time.Minute)
	e.do("POST", "/api/v1/auth/resend-verification", s.access, nil).want(202)
	e.do("POST", "/api/v1/auth/verify-email", s.access, obj{"code": e.mailedCode("a@serverhelm.test")}).want(200)
}

func TestLogin(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.registerVerified("a@serverhelm.test")

	r := e.do("POST", "/api/v1/auth/login", "", obj{
		"email": " A@serverhelm.test", "password": testPassword, "device_label": strings.Repeat("ğ", 150) + "\x00",
	})
	if got := r.session(200); got.userID != s.userID || got.refresh == s.refresh {
		t.Errorf("unexpected session %+v", got)
	}
	if n := e.count(`SELECT count(DISTINCT family_id) FROM refresh_tokens`); n != 2 {
		t.Errorf("families = %d, want 2", n)
	}

	// "No such account" and "wrong password" must be indistinguishable.
	wrong := e.login("a@serverhelm.test", "wrong password").wantError(401, "invalid_credentials")
	missing := e.login("nobody@serverhelm.test", "wrong password").wantError(401, "invalid_credentials")
	if !reflect.DeepEqual(wrong, missing) {
		t.Errorf("responses differ: %v / %v", wrong, missing)
	}

	e.exec(`UPDATE users SET status = 'disabled'`)
	e.login("a@serverhelm.test", testPassword).wantError(401, "account_disabled")
	// Without the password nobody learns that the account is disabled.
	e.login("a@serverhelm.test", "wrong password").wantError(401, "invalid_credentials")
	e.refresh(s.refresh).wantError(401, "account_disabled")
}

func TestLoginFailureLimit(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	e.register("a@serverhelm.test")
	for range 7 { // successful logins never count
		e.login("a@serverhelm.test", testPassword).want(200)
	}
	for _, email := range []string{"a@serverhelm.test", "nobody@serverhelm.test"} {
		for range 5 {
			e.login(email, "wrong password").wantError(401, "invalid_credentials")
		}
		r := e.login(strings.ToUpper(email), testPassword)
		r.wantError(429, "rate_limited")
		if r.header.Get("Retry-After") != "900" {
			t.Errorf("Retry-After = %q", r.header.Get("Retry-After"))
		}
	}
	e.clk.Advance(15 * time.Minute)
	e.login("a@serverhelm.test", testPassword).want(200)
}

func TestIPLimits(t *testing.T) {
	t.Parallel()
	for _, tt := range []struct {
		path  string
		limit int
	}{
		{"/api/v1/auth/login", 10},
		{"/api/v1/auth/register", 5},
		{"/api/v1/auth/forgot-password", 10},
	} {
		t.Run(tt.path, func(t *testing.T) {
			t.Parallel()
			e := newEnv(t)
			for range tt.limit {
				e.doFrom("192.0.2.1", "POST", tt.path, "", obj{}).want(422)
			}
			e.doFrom("192.0.2.1", "POST", tt.path, "", obj{}).wantError(429, "rate_limited")
			e.doFrom("192.0.2.2", "POST", tt.path, "", obj{}).want(422)
		})
	}
}

func TestRefreshRotationAndReuse(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	first := e.register("a@serverhelm.test")
	other := e.login("a@serverhelm.test", testPassword).session(200)

	second := e.refresh(first.refresh).session(200)
	if second.refresh == first.refresh {
		t.Fatal("refresh token was not rotated")
	}
	third := e.refresh(second.refresh).session(200)

	// Replaying a rotated token kills the family, including its newest token.
	e.refresh(first.refresh).wantError(401, "refresh_invalid")
	e.refresh(third.refresh).wantError(401, "refresh_invalid")
	if n := e.count(`SELECT count(*) FROM refresh_tokens WHERE revoked_at IS NULL`); n != 1 {
		t.Errorf("active tokens = %d, want only the other session's", n)
	}
	e.refresh(other.refresh).session(200)
	e.refresh("unknown").wantError(401, "refresh_invalid")
}

func TestRefreshExpires(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("a@serverhelm.test")
	e.clk.Advance(30 * 24 * time.Hour)
	e.refresh(s.refresh).wantError(401, "refresh_invalid")
}

func TestConcurrentRefreshIssuesOneSession(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("a@serverhelm.test")
	var wg sync.WaitGroup
	statuses := make([]int, 4)
	for i := range statuses {
		wg.Go(func() {
			statuses[i] = e.doFrom("192.0.2.1", "POST", "/api/v1/auth/refresh", "", obj{"refresh_token": s.refresh}).status
		})
	}
	wg.Wait()
	slices.Sort(statuses)
	if !reflect.DeepEqual(statuses, []int{200, 401, 401, 401}) {
		t.Errorf("statuses = %v", statuses)
	}
}

func TestLogout(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	a := e.register("a@serverhelm.test")
	aOther := e.login("a@serverhelm.test", testPassword).session(200)
	b := e.register("b@serverhelm.test")
	for tok, user := range map[string]string{"fcm-a": a.userID, "fcm-b": b.userID} {
		e.exec(`INSERT INTO device_tokens (user_id, fcm_token, platform, last_used_at) VALUES ($1, $2, 'android', now())`, user, tok)
	}

	logout := func(refresh, fcm string) {
		t.Helper()
		e.do("POST", "/api/v1/auth/logout", "", obj{"refresh_token": refresh, "fcm_token": fcm}).want(204)
	}
	logout(a.refresh, "fcm-b") // someone else's device stays
	if n := e.count(`SELECT count(*) FROM device_tokens`); n != 2 {
		t.Errorf("device tokens = %d, want 2", n)
	}
	logout(aOther.refresh, "fcm-a")
	if n := e.count(`SELECT count(*) FROM device_tokens WHERE fcm_token = 'fcm-a'`); n != 0 {
		t.Error("own device token was not deleted")
	}
	logout("unknown", "fcm-b")
	e.do("POST", "/api/v1/auth/logout", "", obj{}).want(204)

	e.refresh(a.refresh).wantError(401, "refresh_invalid")
	e.refresh(b.refresh).session(200)
}

func TestVerifyEmail(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("a@serverhelm.test")
	code := e.mailedCode("a@serverhelm.test")
	verify := func(code string) response {
		return e.do("POST", "/api/v1/auth/verify-email", s.access, obj{"code": code})
	}

	verify("12345").wantField("code")
	verify(wrongCode(code)).wantError(422, "code_incorrect")
	v := verify(code[:3] + " " + code[3:]).want(200).json()
	if v["email_verified"] != true {
		t.Errorf("user = %v", v)
	}
	e.do("PATCH", "/api/v1/me", s.access, obj{"display_name": "Yeni"}).want(200)

	verify(code).want(200) // repeating is harmless
	e.do("POST", "/api/v1/auth/resend-verification", s.access, nil).wantError(409, "email_already_verified")
	e.do("PATCH", "/api/v1/me/email", s.access, obj{"email": "b@serverhelm.test"}).wantError(409, "email_already_verified")
}

func wrongCode(code string) string {
	if code[0] == '0' {
		return "1" + code[1:]
	}
	return "0" + code[1:]
}

func TestVerifyEmailAttemptsAndExpiry(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("a@serverhelm.test")
	verify := func(code string) response {
		return e.do("POST", "/api/v1/auth/verify-email", s.access, obj{"code": code})
	}

	code := e.mailedCode("a@serverhelm.test")
	for range 5 {
		verify(wrongCode(code)).wantError(422, "code_incorrect")
	}
	verify(code).wantError(410, "code_expired") // even the right code is dead now

	e.clk.Advance(time.Minute)
	e.do("POST", "/api/v1/auth/resend-verification", s.access, nil).want(202)
	fresh := e.mailedCode("a@serverhelm.test")
	e.clk.Advance(14 * time.Minute)
	s.access = e.login("a@serverhelm.test", testPassword).session(200).access
	e.clk.Advance(time.Minute)
	verify(fresh).wantError(410, "code_expired")
}

func TestVerifyEmailIsPerUser(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	e.register("a@serverhelm.test")
	codeA := e.mailedCode("a@serverhelm.test")
	b := e.register("b@serverhelm.test")
	if codeB := e.mailedCode("b@serverhelm.test"); codeB == codeA {
		t.Skip("both users drew the same code")
	}
	e.do("POST", "/api/v1/auth/verify-email", b.access, obj{"code": codeA}).wantError(422, "code_incorrect")
}

func TestResendVerificationLimits(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("a@serverhelm.test")
	old := e.mailedCode("a@serverhelm.test")
	resend := func() response { return e.do("POST", "/api/v1/auth/resend-verification", s.access, nil) }

	r := resend() // the registration mail started the wait
	r.wantError(429, "rate_limited")
	if r.header.Get("Retry-After") != "60" {
		t.Errorf("Retry-After = %q", r.header.Get("Retry-After"))
	}
	e.clk.Advance(time.Minute)
	resend().want(202)
	if fresh := e.mailedCode("a@serverhelm.test"); fresh != old {
		e.do("POST", "/api/v1/auth/verify-email", s.access, obj{"code": old}).wantError(422, "code_incorrect")
	}
	for range 3 {
		e.clk.Advance(time.Minute)
		resend().want(202)
	}
	e.clk.Advance(time.Minute)
	resend().wantError(429, "rate_limited") // 5 per hour, registration included
}

func TestChangeEmail(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	e.register("taken@serverhelm.test")
	e.runBackground()
	s := e.register("typo@serverhelm.test")
	oldCode := e.mailedCode("typo@serverhelm.test")
	change := func(email string) response {
		return e.do("PATCH", "/api/v1/me/email", s.access, obj{"email": email})
	}

	e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": "typo@serverhelm.test"}).want(202)
	oldLink := e.mailedResetToken("typo@serverhelm.test")

	e.clk.Advance(time.Minute)
	change("bad").wantField("email")
	change("taken@serverhelm.test").wantError(409, "email_taken")
	// A rejected change sent no code, so it must not start the wait.
	if v := change(" Right@serverhelm.test ").want(200).json(); v["email"] != "right@serverhelm.test" || v["email_verified"] != false {
		t.Errorf("user = %v", v)
	}
	code := e.mailedCode("right@serverhelm.test")
	change("again@serverhelm.test").wantError(429, "rate_limited")

	// Neither secret mailed to the old address may verify the new one.
	e.do("POST", "/api/v1/auth/reset-password", "", obj{"token": oldLink, "password": testPassword}).wantError(410, "reset_link_invalid")
	if oldCode != code {
		e.do("POST", "/api/v1/auth/verify-email", s.access, obj{"code": oldCode}).wantError(422, "code_incorrect")
	}
	e.do("POST", "/api/v1/auth/verify-email", s.access, obj{"code": code}).want(200)
}

func TestForgotPasswordDoesNotRevealAccounts(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	e.register("a@serverhelm.test")
	e.runBackground()

	forgot := func(email string) response {
		return e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": email})
	}
	known, unknown := forgot("a@serverhelm.test").want(202), forgot("nobody@serverhelm.test").want(202)
	known.header.Del("X-Request-Id")
	unknown.header.Del("X-Request-Id")
	if string(known.body) != string(unknown.body) || !reflect.DeepEqual(known.header, unknown.header) {
		t.Errorf("responses differ: %+v / %+v", known, unknown)
	}
	// Equal timing: nothing account-dependent happened before the response.
	if e.queue.pending() != 2 || e.count(`SELECT count(*) FROM user_tokens WHERE purpose = 'password_reset'`) != 0 {
		t.Error("account-dependent work ran inside the request")
	}
	if sent := e.runBackground(); len(sent) != 1 || sent[0].To != "a@serverhelm.test" {
		t.Errorf("sent = %+v", sent)
	}

	// The per-address limit is the same for both.
	for _, email := range []string{"a@serverhelm.test", "nobody@serverhelm.test"} {
		forgot(email).want(202)
		forgot(email).want(202)
		forgot(email).wantError(429, "rate_limited")
	}
	e.runBackground()

	e.clk.Advance(time.Hour)
	e.exec(`UPDATE users SET status = 'disabled'`)
	forgot("a@serverhelm.test").want(202)
	if sent := e.runBackground(); len(sent) != 0 {
		t.Error("disabled account received a reset link")
	}
}

func TestResetPassword(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("a@serverhelm.test")
	other := e.login("a@serverhelm.test", testPassword).session(200)
	e.runBackground()
	forgot := func() string {
		t.Helper()
		e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": "a@serverhelm.test"}).want(202)
		return e.mailedResetToken("a@serverhelm.test")
	}
	const newPassword = "another good password"
	reset := func(tok, pw string) response {
		return e.doFrom("192.0.2.7", "POST", "/api/v1/auth/reset-password", "", obj{"token": tok, "password": pw})
	}

	superseded := forgot()
	link := forgot()
	reset(superseded, newPassword).wantError(410, "reset_link_invalid")
	reset("unknown", newPassword).wantError(410, "reset_link_invalid")
	reset(link, "short").wantField("password") // must not consume the link
	reset(link, newPassword).want(204)
	reset(link, newPassword).wantError(410, "reset_link_invalid")

	e.refresh(s.refresh).wantError(401, "refresh_invalid")
	e.refresh(other.refresh).wantError(401, "refresh_invalid")
	e.login("a@serverhelm.test", testPassword).wantError(401, "invalid_credentials")
	fresh := e.login("a@serverhelm.test", newPassword).want(200).json()
	if fresh["user"].(obj)["email_verified"] != true {
		t.Error("reset link must verify the address")
	}
	e.wantAudit("account.password_reset", s.userID, "192.0.2.7")

	expired := forgot()
	e.clk.Advance(30 * time.Minute)
	reset(expired, newPassword).wantError(410, "reset_link_invalid")
}

// A phone that a reset signed out gets no more pushes. Changing the password while signed
// in, and a reset that fails, leave the phones alone.
func TestResetPasswordRemovesDevices(t *testing.T) {
	t.Parallel()
	e, owner, server, alert := pushEnv(t)
	guest := e.registerVerified("b@serverhelm.test")
	e.addMember(server, guest, "viewer")
	register := func(by session, token string) {
		t.Helper()
		e.do("POST", "/api/v1/devices", by.access, obj{"fcm_token": token, "platform": "android"}).want(204)
	}
	devices := func(want ...string) {
		t.Helper()
		var got []string
		e.query(&got, `SELECT coalesce(array_agg(fcm_token ORDER BY fcm_token), '{}') FROM device_tokens`)
		if !slices.Equal(got, want) {
			t.Fatalf("devices = %v, want %v", got, want)
		}
	}
	// pushed returns the devices that a new notification of the owner reaches.
	pushed := func() []string {
		t.Helper()
		e.notification(owner.userID, alert, "CPU %92")
		e.sendPushes()
		return e.phones.tried()
	}
	register(owner, "phone")
	register(owner, "tablet")
	register(guest, "guest-phone")

	const newPassword = "another good password"
	e.do("POST", "/api/v1/me/password", owner.access, obj{"current_password": testPassword, "new_password": newPassword}).want(204)
	devices("guest-phone", "phone", "tablet")

	e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": "a@serverhelm.test"}).want(202)
	link := e.mailedResetToken("a@serverhelm.test")
	reset := func() response {
		return e.do("POST", "/api/v1/auth/reset-password", "", obj{"token": link, "password": testPassword})
	}
	// Without its audit record the whole reset is undone.
	e.exec(`ALTER TABLE audit_logs ADD CONSTRAINT block_writes CHECK (false) NOT VALID`)
	reset().wantError(500, "internal")
	devices("guest-phone", "phone", "tablet")
	e.exec(`ALTER TABLE audit_logs DROP CONSTRAINT block_writes`)

	waiting := e.notification(owner.userID, alert, "CPU %92")
	reset().want(204)
	devices("guest-phone")
	e.sendPushes()
	e.wantPush(waiting, "skipped", 1) // looked for a phone once
	if reached := pushed(); len(reached) != 0 {
		t.Errorf("a push reached %v after the reset", reached)
	}

	register(e.login("a@serverhelm.test", testPassword).session(200), "phone")
	devices("guest-phone", "phone")
	if reached := pushed(); !slices.Equal(reached, []string{"phone"}) {
		t.Errorf("a push reached %v, want the phone that signed in again", reached)
	}
}

func TestProfile(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.registerVerified("a@serverhelm.test")
	if v := e.do("PATCH", "/api/v1/me", s.access, obj{"display_name": " Elif Kaya ", "email": "x@y.test"}).want(200).json(); v["display_name"] != "Elif Kaya" || v["email"] != "a@serverhelm.test" {
		t.Errorf("user = %v", v)
	}
	e.do("PATCH", "/api/v1/me", s.access, obj{"display_name": ""}).wantField("display_name")
	if v := e.do("GET", "/api/v1/me", s.access, nil).want(200).json(); v["display_name"] != "Elif Kaya" || v["email_verified"] != true {
		t.Errorf("user = %v", v)
	}
}

func TestChangePassword(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.registerVerified("a@serverhelm.test")
	other := e.login("a@serverhelm.test", testPassword).session(200)
	e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": "a@serverhelm.test"}).want(202)
	link := e.mailedResetToken("a@serverhelm.test")
	const newPassword = "another good password"
	change := func(current, next string) response {
		return e.doFrom("192.0.2.9", "POST", "/api/v1/me/password", s.access, obj{"current_password": current, "new_password": next})
	}

	change(testPassword, "short").wantField("new_password")
	if m := change("wrong password", newPassword).wantError(401, "invalid_credentials")["message"]; m != "Mevcut parola hatalı." {
		t.Errorf("message = %v", m)
	}
	if e.count(`SELECT count(*) FROM audit_logs`) != 0 {
		t.Error("failed change was audited as done")
	}
	change(testPassword, newPassword).want(204)

	e.refresh(other.refresh).wantError(401, "refresh_invalid")
	e.refresh(s.refresh).session(200) // the caller stays signed in
	e.do("POST", "/api/v1/auth/reset-password", "", obj{"token": link, "password": newPassword}).wantError(410, "reset_link_invalid")
	e.login("a@serverhelm.test", testPassword).wantError(401, "invalid_credentials")
	e.login("a@serverhelm.test", newPassword).want(200)
	e.wantAudit("account.password_changed", s.userID, "192.0.2.9")
}

// wantAudit asserts that exactly one audit record exists, with empty metadata.
func (e *env) wantAudit(action, userID, ip string) {
	e.t.Helper()
	var gotAction, result, actor, gotIP string
	var metadata json.RawMessage
	var serverNull bool
	err := e.pool.QueryRow(context.Background(), `
		SELECT action, result, actor_user_id::text, host(ip), metadata, server_id IS NULL AND target_type IS NULL FROM audit_logs`,
	).Scan(&gotAction, &result, &actor, &gotIP, &metadata, &serverNull)
	if err != nil {
		e.t.Fatal(err)
	}
	if n := e.count(`SELECT count(*) FROM audit_logs`); n != 1 || gotAction != action || result != "success" ||
		actor != userID || gotIP != ip || string(metadata) != "{}" || !serverNull {
		e.t.Errorf("audit (%d rows) = %s %s actor=%s ip=%s metadata=%s", n, gotAction, result, actor, gotIP, metadata)
	}
}
