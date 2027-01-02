package handler_test

import (
	"fmt"
	"net/url"
	"strings"
	"testing"
	"time"
)

func (e *env) deleteAccount(s session, password string) response {
	e.t.Helper()
	return e.do("POST", "/api/v1/me/delete", s.access, obj{"password": password})
}

// registerNamed returns a verified account with a name that appears nowhere else.
func (e *env) registerNamed(email, name string) session {
	e.t.Helper()
	s := e.registerVerified(email)
	e.do("PATCH", "/api/v1/me", s.access, obj{"display_name": name}).want(200)
	return s
}

// wantNowhere fails for every text or jsonb column that contains one of the words.
func (e *env) wantNowhere(words ...string) {
	e.t.Helper()
	var columns []string
	e.query(&columns, `
		SELECT array_agg(table_name || '.' || column_name) FROM information_schema.columns
		WHERE table_schema = current_schema() AND data_type IN ('text', 'jsonb', 'ARRAY')`)
	if len(columns) < 30 {
		e.t.Fatalf("only %d columns found", len(columns))
	}
	for _, c := range columns {
		table, column, _ := strings.Cut(c, ".")
		for _, word := range words {
			if n := e.count(fmt.Sprintf(`SELECT count(*) FROM %q WHERE strpos(%q::text, $1) > 0`, table, column), word); n != 0 {
				e.t.Errorf("%s still contains %q in %d rows", c, word, n)
			}
		}
	}
}

func TestDeleteAccount(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	home, office, gone := e.createServer(owner, "Ev"), e.createServer(owner, "Ofis"), e.createServer(owner, "Eski")
	const email, name = "leaving@serverhelm.test", "Zübeyde Ayrılan"
	user := e.registerNamed(email, name)
	// Joining puts the name into the audit log.
	e.accept(user, e.createInvite(owner, home, "admin", 1).code).want(200)
	e.accept(user, e.createInvite(owner, office, "viewer", 1).code).want(200)
	e.accept(user, e.createInvite(owner, gone, "admin", 1).code).want(200)
	e.do("DELETE", "/api/v1/servers/"+gone, owner.access, nil).want(204)
	// From before permissions were set per member. Another person's record stays.
	e.storedAudit(home, owner.userID, "service_permission.updated", "success", obj{"member_name": name}, e.clk.Now())
	e.storedAudit(home, owner.userID, "service_permission.updated", "success", obj{"member_name": "Elif"}, e.clk.Now())

	invite := e.createInvite(user, home, "viewer", 5)
	service := e.service(home, "minecraft", "running")
	command := e.storedCommand(user, home, service, "restart", "succeeded")
	alert := e.alert(home, "open")
	e.exec(`UPDATE alerts SET status = 'acknowledged', acknowledged_by = $1, acknowledged_at = opened_at WHERE id = $2`, user.userID, alert)
	e.notification(user.userID, alert, "CPU yüksek")
	e.do("PUT", "/api/v1/me/notification-preferences", user.access, preference()).want(200)
	e.do("PUT", "/api/v1/me/notification-preferences/servers/"+home, user.access, preference()).want(200)
	e.do("POST", "/api/v1/devices", user.access, obj{"fcm_token": "phone-of-user", "platform": "android"})
	e.device(user.userID, "other-phone-of-user")
	other := e.login(email, testPassword).session(200)
	e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": email}).want(202)
	link := e.mailedResetToken(email)

	if m := e.deleteAccount(user, "wrong password").wantError(401, "invalid_credentials")["message"]; m != "Parola hatalı." {
		t.Errorf("message = %v", m)
	}
	e.do("GET", "/api/v1/me", user.access, nil).want(200)
	e.deleteAccount(user, testPassword).want(204)

	// Nothing of theirs works any more.
	for _, s := range []session{user, other} {
		e.do("GET", "/api/v1/me", s.access, nil).wantError(401, "account_disabled")
		e.refresh(s.refresh).wantError(401, "refresh_invalid")
	}
	e.deleteAccount(user, testPassword).wantError(401, "account_disabled")
	e.login(email, testPassword).wantError(401, "invalid_credentials")
	e.login(user.userID+"@deleted.invalid", testPassword).wantError(401, "invalid_credentials")
	e.do("POST", "/api/v1/auth/reset-password", "", obj{"token": link, "password": "another long password"}).wantError(410, "reset_link_invalid")
	for _, address := range []string{email, user.userID + "@deleted.invalid"} {
		e.do("POST", "/api/v1/auth/forgot-password", "", obj{"email": address}).want(202)
		if sent := e.runBackground(); len(sent) != 0 {
			t.Errorf("mail to %s: %+v", address, sent)
		}
	}
	guest := e.registerVerified("guest@serverhelm.test")
	e.accept(guest, invite.code).wantError(410, "invite_revoked")

	// Nothing says who they were.
	e.wantNowhere(email, name, "phone-of-user")
	for _, table := range []string{"refresh_tokens", "user_tokens", "device_tokens", "notifications", "notification_preferences", "server_members"} {
		if n := e.count(`SELECT count(*) FROM `+table+` WHERE user_id = $1`, user.userID); n != 0 {
			t.Errorf("%d rows left in %s", n, table)
		}
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE actor_user_id = $1 AND ip IS NOT NULL`, user.userID); n != 0 {
		t.Errorf("%d audit records keep the address", n)
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE actor_user_id = $1 AND server_id IS NULL AND action <> 'account.deleted'`, user.userID); n != 0 {
		t.Errorf("%d records without a server are left", n)
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE actor_user_id = $1 AND action = 'account.deleted' AND server_id IS NULL AND target_id IS NULL AND metadata = '{}'`, user.userID); n != 1 {
		t.Errorf("%d account.deleted records, want 1", n)
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE metadata->>'member_name' = 'Elif'`); n != 1 {
		t.Error("the name of somebody else was replaced")
	}
	if n := e.count(`SELECT count(*) FROM audit_logs WHERE actor_user_id = $1 AND ip IS NOT NULL`, owner.userID); n == 0 {
		t.Error("the owner's addresses are gone, too")
	}

	// The servers keep their history.
	for server, role := range map[string]string{home: "admin", office: "viewer"} {
		items := e.auditLogs(owner, server, url.Values{"action": {"member.account_deleted"}}).want(200).json()["items"].([]any)
		if len(items) != 1 {
			t.Fatalf("member.account_deleted records = %v", items)
		}
		record := items[0].(obj)
		if record["actor"].(obj)["display_name"] != "Silinmiş kullanıcı" || record["metadata"].(obj)["role"] != role {
			t.Errorf("record = %v", record)
		}
	}
	if by := e.commandJSON(owner, command)["requested_by"].(obj)["display_name"]; by != "Silinmiş kullanıcı" {
		t.Errorf("command by %v", by)
	}
	e.do("GET", "/api/v1/alerts", owner.access, nil).want(200)
	if members := e.do("GET", "/api/v1/servers/"+home+"/members", owner.access, nil).want(200); strings.Contains(string(members.body), user.userID) {
		t.Errorf("still a member: %s", members.body)
	}
	if strings.Contains(e.logs.String(), testPassword) {
		t.Error("the password is in the log")
	}

	// The address is free, and the new account has nothing to do with the old one.
	again := e.registerVerified(email)
	if again.userID == user.userID {
		t.Error("the old account came back")
	}
	if items := e.do("GET", "/api/v1/servers", again.access, nil).want(200).json()["items"].([]any); len(items) != 0 {
		t.Errorf("servers of the new account = %v", items)
	}
}

func TestDeleteAccountNeedsNoVerifiedEmail(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("typo@serverhelm.test")
	e.deleteAccount(s, testPassword).want(204)
	e.wantNowhere("typo@serverhelm.test")
}

func TestDeleteAccountOfAnOwner(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	id := e.createServer(owner, "Ev")
	before := e.contents()
	e.deleteAccount(owner, "wrong password").wantError(401, "invalid_credentials") // says nothing about servers
	e.deleteAccount(owner, testPassword).wantError(409, "owned_servers_exist")
	if e.contents() != before {
		t.Error("the rejected deletion changed something")
	}
	e.do("DELETE", "/api/v1/servers/"+id, owner.access, nil).want(204)
	e.deleteAccount(owner, testPassword).want(204)
}

func TestDeleteAccountLimitsGuesses(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s, other := e.registerVerified("a@serverhelm.test"), e.registerVerified("b@serverhelm.test")
	e.createServer(s, "Ev")
	for range 7 {
		e.deleteAccount(s, testPassword).want(409) // the right password does not count
	}
	for range 5 {
		e.deleteAccount(s, "wrong password").want(401)
	}
	limited := e.deleteAccount(s, testPassword)
	limited.wantError(429, "rate_limited")
	if limited.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	e.deleteAccount(other, testPassword).want(204)
	e.clk.Advance(15*time.Minute + time.Second)
	e.login("a@serverhelm.test", testPassword).session(200)
	fresh := e.login("a@serverhelm.test", testPassword).session(200)
	e.deleteAccount(fresh, testPassword).want(409)
}

// What a user starts while their account is being deleted must not survive it.
func TestDeleteAccountRaces(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	home, office := e.createServer(owner, "Ev"), e.createServer(owner, "Ofis")
	// The queue starts behind the row of the user.
	const userLock = `SELECT pg_backend_pid() FROM users WHERE id = $1 FOR NO KEY UPDATE`
	n := 0
	leaving := func() session {
		n++
		s := e.registerVerified(fmt.Sprintf("leaving%d@serverhelm.test", n))
		e.addMember(home, s, "viewer")
		return s
	}
	adds := map[string]func(s session) response{
		"create a server": func(s session) response {
			return e.do("POST", "/api/v1/servers", s.access, obj{"name": "Yazlık"})
		},
		"accept an invite": func(s session) response {
			return e.accept(s, e.createInvite(owner, office, "viewer", 1).code)
		},
		"register a phone": func(s session) response {
			return e.do("POST", "/api/v1/devices", s.access, obj{"fcm_token": "phone", "platform": "android"})
		},
		"save a preference": func(s session) response {
			return e.do("PUT", "/api/v1/me/notification-preferences", s.access, preference())
		},
		"change the name": func(s session) response {
			return e.do("PATCH", "/api/v1/me", s.access, obj{"display_name": "Geç Kalan"})
		},
	}
	for name, add := range adds {
		t.Run(name+" after", func(_ *testing.T) {
			s := leaving()
			got := e.raceBehind(userLock, list(s.userID),
				func() response { return e.deleteAccount(s, testPassword) },
				func() response { return add(s) })
			got[0].want(204)
			got[1].wantError(401, "account_disabled")
			e.wantNothingOf(s)
		})
	}

	t.Run("create a server before", func(_ *testing.T) {
		s := leaving()
		got := e.raceBehind(userLock, list(s.userID),
			func() response { return adds["create a server"](s) },
			func() response { return e.deleteAccount(s, testPassword) })
		got[0].want(201)
		got[1].wantError(409, "owned_servers_exist")
	})
	t.Run("accept an invite before", func(_ *testing.T) {
		s := leaving()
		got := e.raceBehind(userLock, list(s.userID),
			func() response { return adds["accept an invite"](s) },
			func() response { return e.deleteAccount(s, testPassword) }) // has not locked the new server
		got[0].want(200)
		got[1].want(204)
		e.wantNothingOf(s)
	})
	t.Run("twice", func(_ *testing.T) {
		s := leaving()
		got := e.raceBehind(userLock, list(s.userID),
			func() response { return e.deleteAccount(s, testPassword) },
			func() response { return e.deleteAccount(s, testPassword) })
		got[0].want(204)
		got[1].wantError(401, "account_disabled")
	})
	t.Run("removed meanwhile", func(_ *testing.T) {
		s := leaving()
		got := e.race(home,
			func() response {
				return e.do("DELETE", "/api/v1/servers/"+home+"/members/"+s.userID, owner.access, nil)
			},
			func() response { return e.deleteAccount(s, testPassword) })
		got[0].want(204)
		got[1].want(204)
		e.wantNothingOf(s)
	})
	t.Run("server deleted meanwhile", func(_ *testing.T) {
		s := leaving()
		got := e.race(home,
			func() response { return e.do("DELETE", "/api/v1/servers/"+home, owner.access, nil) },
			func() response { return e.deleteAccount(s, testPassword) })
		got[0].want(204)
		got[1].want(204)
		e.wantNothingOf(s)
	})
}

// wantNothingOf checks that nothing belongs to a deleted account.
func (e *env) wantNothingOf(s session) {
	e.t.Helper()
	if n := e.count(`SELECT (SELECT count(*) FROM server_members WHERE user_id = $1) + (SELECT count(*) FROM servers WHERE owner_id = $1)
		+ (SELECT count(*) FROM device_tokens WHERE user_id = $1) + (SELECT count(*) FROM notification_preferences WHERE user_id = $1)
		+ (SELECT count(*) FROM users WHERE id = $1 AND (status <> 'disabled' OR display_name <> 'Silinmiş kullanıcı'))`, s.userID); n != 0 {
		e.t.Errorf("%d rows still belong to the deleted account", n)
	}
}
