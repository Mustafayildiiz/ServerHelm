package handler_test

import (
	"context"
	"errors"
	"reflect"
	"slices"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

// roleCeiling is copied by hand from docs/06-kimlik-ve-yetki.md: the roles that the
// key may give, which are also the roles of the members they may edit.
var roleCeiling = map[string][]string{
	"owner": {"admin", "operator", "viewer"},
	"admin": {"operator", "viewer"},
}

var allRoles = []string{"owner", "admin", "operator", "viewer"}

// grant is a service permission with the given flags; the others are false.
func grant(serviceID string, flags ...string) obj {
	g := flagsOf(flags...)
	g["service_id"] = serviceID
	return g
}

func flagsOf(flags ...string) obj {
	g := obj{}
	for _, name := range []string{"can_start", "can_stop", "can_restart", "can_logs"} {
		g[name] = slices.Contains(flags, name)
	}
	return g
}

func (e *env) setGrants(by session, serverID, userID string, grants ...any) response {
	e.t.Helper()
	return e.do("PUT", memberPath(serverID, userID)+"/service-permissions", by.access, obj{"items": list(grants...)})
}

func memberPath(serverID, userID string) string {
	return "/api/v1/servers/" + serverID + "/members/" + userID
}

// roleOf returns the role of a user on a server, or "" for someone who is no member.
func (e *env) roleOf(serverID, userID string) string {
	e.t.Helper()
	var role string
	e.query(&role, `SELECT coalesce(max(r.name), '') FROM server_members m JOIN roles r ON r.id = m.role_id WHERE m.server_id = $1 AND m.user_id = $2`, serverID, userID)
	return role
}

// race lets requests queue up behind the lock on a server, in the given order, and
// then releases them together. All of them have passed their checks before the lock,
// so each must notice what the ones ahead of it changed.
func (e *env) race(serverID string, requests ...func() response) []response {
	e.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	tx, err := e.pool.Begin(ctx)
	if err != nil {
		e.t.Fatal(err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	var holder int
	if err := tx.QueryRow(ctx, `SELECT pg_backend_pid() FROM servers WHERE id = $1 FOR UPDATE`, serverID).Scan(&holder); err != nil {
		e.t.Fatal(err)
	}

	answers := make([]chan response, len(requests))
	for i, send := range requests {
		answers[i] = make(chan response, 1)
		go func() { answers[i] <- send() }()
		// Whoever waits in the queue is blocked by the holder or by another waiter.
		for waiting := 0; waiting <= i; {
			if err := e.pool.QueryRow(ctx, `
				WITH RECURSIVE queue(pid) AS (
					SELECT pid FROM pg_stat_activity WHERE $1::int = ANY(pg_blocking_pids(pid))
					UNION
					SELECT a.pid FROM pg_stat_activity a JOIN queue q ON q.pid = ANY(pg_blocking_pids(a.pid))
				) SELECT count(*) FROM queue`, holder).Scan(&waiting); err != nil {
				e.t.Fatalf("request %d did not reach the lock: %v", i+1, err)
			}
		}
	}
	if err := tx.Commit(ctx); err != nil {
		e.t.Fatal(err)
	}
	out := make([]response, 0, len(requests))
	for _, answer := range answers {
		out = append(out, e.answer(answer))
	}
	return out
}

func TestListMembers(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft, jellyfin, idle := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "stopped"), e.service(id, "nextcloud", "stopped")

	// They joined in another order than their roles have.
	e.addMember(id, admin, "admin")
	viewer, first, second := e.newMember(id, "viewer"), e.newMember(id, "operator"), e.newMember(id, "operator")
	for i, userID := range []string{owner.userID, viewer, first, second, admin.userID} {
		e.exec(`UPDATE server_members SET created_at = $1 WHERE user_id = $2`, e.clk.Now().Add(time.Duration(i)*time.Hour), userID)
	}
	e.setGrants(owner, id, first, grant(minecraft, "can_start", "can_logs"), grant(jellyfin, "can_restart"), grant(idle)).want(200)
	e.setGrants(owner, id, second, grant(idle, "can_stop")).want(200)
	e.setGrants(owner, id, second).want(200)

	for role, s := range map[string]session{"owner": owner, "admin": admin} {
		member := func(userID, name, email, memberRole, joinedAt string, permitted float64) obj {
			return obj{
				"user_id": userID, "display_name": name, "email": email, "role": memberRole,
				"permitted_service_count": permitted, "can_edit": slices.Contains(roleCeiling[role], memberRole), "joined_at": joinedAt,
			}
		}
		want := obj{"items": list(
			member(owner.userID, "Ahmet", "a@serverhelm.test", "owner", "2026-01-31T12:00:00Z", 0),
			member(admin.userID, "Ahmet", "b@serverhelm.test", "admin", "2026-01-31T16:00:00Z", 0),
			member(first, "Zeynep", first+"@serverhelm.test", "operator", "2026-01-31T14:00:00Z", 2),
			member(second, "Zeynep", second+"@serverhelm.test", "operator", "2026-01-31T15:00:00Z", 0),
			member(viewer, "Zeynep", viewer+"@serverhelm.test", "viewer", "2026-01-31T13:00:00Z", 0),
		)}
		if got := e.do("GET", "/api/v1/servers/"+id+"/members", s.access, nil).want(200).json(); !reflect.DeepEqual(got, want) {
			t.Errorf("members as %s =\n%v, want\n%v", role, got, want)
		}
	}
}

// TestRoleCeiling tries every change of a member as everyone who manages members.
func TestRoleCeiling(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.addMember(id, admin, "admin")

	for actor, s := range map[string]session{"owner": owner, "admin": admin} {
		may := func(role string) bool { return slices.Contains(roleCeiling[actor], role) }
		for _, target := range allRoles {
			member := func() string {
				if target == "owner" { // a server has only one
					return owner.userID
				}
				return e.newMember(id, target)
			}
			check := func(r response, userID string, allowed bool, success int) {
				t.Helper()
				switch {
				case target == "owner":
					r.wantError(409, "owner_protected")
				case !allowed:
					r.wantError(403, "role_ceiling")
				default:
					r.want(success)
					return
				}
				if got := e.roleOf(id, userID); got != target {
					t.Errorf("after a rejected change the %s has role %q", target, got)
				}
			}
			for _, role := range allRoles {
				userID := member()
				r := e.do("PATCH", memberPath(id, userID), s.access, obj{"role": role})
				check(r, userID, may(target) && may(role), 200)
				if r.status == 200 && (r.json()["role"] != role || e.roleOf(id, userID) != role) {
					t.Errorf("%s set %s to %s, got %s", actor, target, role, r.body)
				}
			}
			userID := member()
			check(e.do("DELETE", memberPath(id, userID), s.access, nil), userID, may(target), 204)
		}
		for _, role := range allRoles {
			r := e.do("POST", "/api/v1/servers/"+id+"/invites", s.access, obj{"role": role})
			if may(role) {
				r.want(201)
			} else {
				r.wantError(403, "role_ceiling")
			}
		}
	}

	// Nobody changes or removes themselves.
	for _, role := range allRoles {
		e.do("PATCH", memberPath(id, admin.userID), admin.access, obj{"role": role}).wantError(403, "role_ceiling")
	}
	e.do("DELETE", memberPath(id, admin.userID), admin.access, nil).wantError(403, "role_ceiling")
	if e.roleOf(id, admin.userID) != "admin" {
		t.Error("an admin changed their own role")
	}
}

func TestChangeRole(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft := e.service(id, "minecraft", "running")
	bystander, user := e.newMember(id, "operator"), e.newMember(id, "operator")
	for _, operator := range []string{user, bystander} {
		e.setGrants(owner, id, operator, grant(minecraft, "can_start")).want(200)
	}
	path := memberPath(id, user)
	e.clk.Advance(time.Second)

	// The same role again keeps everything and is not recorded.
	v := e.do("PATCH", path, owner.access, obj{"role": "operator"}).want(200).json()
	if v["role"] != "operator" || v["permitted_service_count"] != 1.0 || len(e.auditRows("created_at = $1", e.clk.Now())) != 0 {
		t.Errorf("unchanged role = %v", v)
	}

	v = e.doFrom("192.0.2.8", "PATCH", path, owner.access, obj{"role": "viewer"}).want(200).json()
	members := e.do("GET", "/api/v1/servers/"+id+"/members", owner.access, nil).want(200).json()["items"].([]any)
	if last := members[len(members)-1]; !reflect.DeepEqual(v, last) || v["role"] != "viewer" || v["permitted_service_count"] != 0.0 {
		t.Errorf("PATCH = %v, want %v", v, last)
	}
	want := []auditRow{{
		Actor: &owner.userID, Server: &id, Target: &user, Action: "member.role_changed", Result: "success", Type: "member", IP: "192.0.2.8",
		Metadata: obj{"member_name": "Zeynep", "old_role": "operator", "new_role": "viewer"}, CreatedAt: e.clk.Now(),
	}}
	if rows := e.auditRows("created_at = $1", e.clk.Now()); !reflect.DeepEqual(rows, want) {
		t.Errorf("audit = %+v", rows)
	}

	// The old permissions do not come back with the role.
	if v = e.do("PATCH", path, owner.access, obj{"role": "operator"}).want(200).json(); v["permitted_service_count"] != 0.0 {
		t.Errorf("operator again = %v", v)
	}
	if n := e.count(`SELECT count(*) FROM service_permissions sp JOIN server_members m ON m.id = sp.server_member_id WHERE m.user_id = $1`, bystander); n != 1 {
		t.Error("another operator lost their permissions")
	}

	for _, body := range []any{nil, "text", obj{"role": 5}} {
		e.do("PATCH", path, owner.access, body).wantError(400, "bad_request")
	}
	for _, role := range []any{"", "root", "Owner", nil} {
		e.do("PATCH", path, owner.access, obj{"role": role}).wantField("role")
	}
	for _, bad := range []string{memberPath("nope", user), memberPath(id, "nope")} {
		e.do("PATCH", bad, owner.access, obj{"role": "viewer"}).wantError(400, "bad_request")
		e.do("DELETE", bad, owner.access, nil).wantError(400, "bad_request")
	}
	e.do("PATCH", memberPath(id, uuid.NewString()), owner.access, obj{"role": "viewer"}).wantError(404, "not_found")
}

// Without the admin role a member's invites end. Everyone else's stay, and so do
// those that ended before.
func TestLosingAdminRevokesInvites(t *testing.T) {
	t.Parallel()
	for name, end := range map[string]func(e *env, owner session, path string){
		"demotion": func(e *env, owner session, path string) {
			e.do("PATCH", path, owner.access, obj{"role": "operator"}).want(200)
		},
		"removal": func(e *env, owner session, path string) { e.do("DELETE", path, owner.access, nil).want(204) },
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			e := newEnv(t)
			owner := e.registerVerified("a@serverhelm.test")
			admin := e.registerVerified("b@serverhelm.test")
			guest := e.registerVerified("c@serverhelm.test")
			id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
			e.addMember(id, admin, "admin")
			e.addMember(other, admin, "admin")

			used, unused := e.createInvite(admin, id, "operator", 3), e.createInvite(admin, id, "viewer", 1)
			e.exec(`UPDATE invite_links SET used_count = 2 WHERE id = $1`, used.id)
			elsewhere, ownersInvite := e.createInvite(admin, other, "viewer", 1), e.createInvite(owner, id, "admin", 1)
			revoked, expired, exhausted := e.createInvite(admin, id, "viewer", 1), e.createInvite(admin, id, "viewer", 1), e.createInvite(admin, id, "viewer", 1)
			earlier := e.clk.Now()
			e.exec(`UPDATE invite_links SET revoked_at = $2 WHERE id = $1`, revoked.id, earlier)
			e.clk.Advance(time.Hour / 6)
			e.exec(`UPDATE invite_links SET expires_at = $2 WHERE id = $1`, expired.id, e.clk.Now())
			e.exec(`UPDATE invite_links SET used_count = 1 WHERE id = $1`, exhausted.id)

			end(e, owner, memberPath(id, admin.userID))

			for _, inv := range []invite{used, unused} {
				e.accept(guest, inv.code).wantError(410, "invite_revoked")
			}
			for _, inv := range []invite{elsewhere, ownersInvite} {
				e.preview(guest, inv.code).want(200)
			}
			e.preview(guest, expired.code).wantError(410, "invite_expired")
			e.preview(guest, exhausted.code).wantError(410, "invite_exhausted")
			if n := e.count(`SELECT count(*) FROM invite_links WHERE id = $1 AND revoked_at = $2`, revoked.id, earlier); n != 1 {
				t.Error("an invite was revoked twice")
			}

			want := map[string]obj{
				used.id:   {"role": "operator", "used_count": 2.0, "max_uses": 3.0},
				unused.id: {"role": "viewer", "used_count": 0.0, "max_uses": 1.0},
			}
			got := map[string]obj{}
			for _, row := range e.auditRows("action = 'invite.revoked'") {
				if *row.Actor != owner.userID || *row.Server != id || row.Type != "invite" || row.Result != "success" {
					t.Errorf("audit = %+v", row)
				}
				got[*row.Target] = row.Metadata
			}
			if !reflect.DeepEqual(got, want) {
				t.Errorf("recorded as revoked: %v, want %v", got, want)
			}
		})
	}
}

func TestRemoveMember(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	operator := e.registerVerified("b@serverhelm.test")
	id, other := e.createServer(owner, "Ev"), e.createServer(owner, "Diğer")
	minecraft := e.service(id, "minecraft", "running")
	for _, server := range []string{id, other} {
		e.addMember(server, operator, "operator")
		e.exec(`INSERT INTO notification_preferences (user_id, server_id) VALUES ($1, $2), ($3, $2)`, operator.userID, server, owner.userID)
	}
	e.exec(`INSERT INTO notification_preferences (user_id) VALUES ($1)`, operator.userID)
	e.setGrants(owner, id, operator.userID, grant(minecraft, "can_start")).want(200)
	e.exec(`INSERT INTO commands (server_id, service_id, requested_by, action, idempotency_key, expires_at)
		VALUES ($1, $2, $3, 'start', gen_random_uuid(), $4)`, id, minecraft, operator.userID, e.clk.Now().Add(time.Minute))
	e.clk.Advance(time.Second)

	if r := e.doFrom("192.0.2.9", "DELETE", memberPath(id, operator.userID), owner.access, nil).want(204); len(r.body) != 0 {
		t.Errorf("body = %s", r.body)
	}
	want := []auditRow{{
		Actor: &owner.userID, Server: &id, Target: &operator.userID, Action: "member.removed", Result: "success", Type: "member", IP: "192.0.2.9",
		Metadata: obj{"member_name": "Ahmet", "role": "operator"}, CreatedAt: e.clk.Now(),
	}}
	if rows := e.auditRows("created_at = $1", e.clk.Now()); !reflect.DeepEqual(rows, want) {
		t.Errorf("audit = %+v", rows)
	}
	if n := e.count(`SELECT count(*) FROM service_permissions`); n != 0 {
		t.Error("service permissions stayed")
	}
	if n := e.count(`SELECT count(*) FROM notification_preferences WHERE user_id = $1 AND server_id = $2`, operator.userID, id); n != 0 {
		t.Error("the notification preference for the server stayed")
	}
	if n := e.count(`SELECT count(*) FROM notification_preferences`); n != 4 {
		t.Errorf("%d notification preferences left, want the 4 others", n)
	}
	if n := e.count(`SELECT count(*) FROM commands WHERE status = 'queued'`); n != 1 {
		t.Error("a command given in time was dropped")
	}

	e.do("GET", "/api/v1/servers/"+id, operator.access, nil).wantError(404, "not_found")
	e.do("GET", "/api/v1/servers/"+other, operator.access, nil).want(200)
	e.do("DELETE", memberPath(id, operator.userID), owner.access, nil).wantError(404, "not_found")

	// Coming back starts without the old permissions.
	e.accept(operator, e.createInvite(owner, id, "operator", 1).code).want(200)
	if n := e.count(`SELECT count(*) FROM service_permissions`); n != 0 {
		t.Error("service permissions came back")
	}
}

func TestServicePermissions(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	operator := e.newMember(id, "operator")
	path := memberPath(id, operator) + "/service-permissions"
	if r := e.do("GET", path, owner.access, nil).want(200); string(r.body) != "{\"items\":[]}\n" {
		t.Errorf("without services = %s", r.body)
	}
	minecraft, jellyfin, old := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "stopped"), e.service(id, "eski", "missing")
	foreign := e.service(e.createServer(owner, "Diğer"), "yabancı", "running")
	names := map[string]string{old: "eski", jellyfin: "jellyfin", minecraft: "minecraft"}

	// permissions is the whole list for the given grants, in the order of the names.
	permissions := func(grants ...obj) obj {
		items := list()
		for _, id := range []string{old, jellyfin, minecraft} {
			item := grant(id)
			for _, g := range grants {
				if g["service_id"] == id {
					item = g
				}
			}
			item["service_name"] = names[id]
			items = append(items, item)
		}
		return obj{"items": items}
	}
	if got := e.do("GET", path, owner.access, nil).want(200).json(); !reflect.DeepEqual(got, permissions()) {
		t.Errorf("at first = %v", got)
	}

	type change struct{ old, new obj }
	for _, tt := range []struct {
		name    string
		body    []any
		want    obj
		audited map[string]change
	}{
		{
			"first grants", list(grant(minecraft, "can_start", "can_stop", "can_logs"), grant(jellyfin, "can_stop"), grant(old)),
			permissions(grant(minecraft, "can_start", "can_stop", "can_logs"), grant(jellyfin, "can_stop")),
			map[string]change{jellyfin: {flagsOf(), flagsOf("can_stop")}, minecraft: {flagsOf(), flagsOf("can_start", "can_stop", "can_logs")}},
		},
		{
			"one of two changes", list(grant(jellyfin, "can_stop"), grant(minecraft, "can_restart")),
			permissions(grant(jellyfin, "can_stop"), grant(minecraft, "can_restart")),
			map[string]change{minecraft: {flagsOf("can_start", "can_stop", "can_logs"), flagsOf("can_restart")}},
		},
		{
			"nothing changes, and a missing flag means no",
			list(obj{"service_id": minecraft, "can_restart": true}, obj{"service_id": jellyfin, "can_stop": true, "service_name": "ignored"}),
			permissions(grant(jellyfin, "can_stop"), grant(minecraft, "can_restart")), map[string]change{},
		},
		{
			"what the list leaves out is taken away", list(grant(old, "can_logs")), permissions(grant(old, "can_logs")),
			map[string]change{old: {flagsOf(), flagsOf("can_logs")}, jellyfin: {flagsOf("can_stop"), flagsOf()}, minecraft: {flagsOf("can_restart"), flagsOf()}},
		},
		{"empty list", list(), permissions(), map[string]change{old: {flagsOf("can_logs"), flagsOf()}}},
	} {
		e.clk.Advance(time.Second)
		if got := e.doFrom("192.0.2.10", "PUT", path, owner.access, obj{"items": tt.body}).want(200).json(); !reflect.DeepEqual(got, tt.want) {
			t.Errorf("%s: PUT =\n%v, want\n%v", tt.name, got, tt.want)
		}
		if got := e.do("GET", path, owner.access, nil).want(200).json(); !reflect.DeepEqual(got, tt.want) {
			t.Errorf("%s: GET =\n%v, want\n%v", tt.name, got, tt.want)
		}
		rows := e.auditRows("created_at = $1", e.clk.Now())
		if len(rows) != len(tt.audited) {
			t.Errorf("%s: %d audit records, want %d", tt.name, len(rows), len(tt.audited))
		}
		for _, row := range rows {
			c := tt.audited[*row.Target]
			want := auditRow{
				Actor: &owner.userID, Server: &id, Target: row.Target, Action: "service_permission.updated", Result: "success", Type: "service",
				IP: "192.0.2.10", CreatedAt: e.clk.Now(),
				Metadata: obj{"member_name": "Zeynep", "service_name": names[*row.Target], "old": c.old, "new": c.new},
			}
			if !reflect.DeepEqual(row, want) {
				t.Errorf("%s: audit = %+v, want %+v", tt.name, row, want)
			}
		}
	}

	// A rejected list changes nothing, not even the services it names correctly.
	e.setGrants(owner, id, operator, grant(minecraft, "can_logs")).want(200)
	before := len(e.auditRows("true"))
	for _, unknown := range []string{foreign, uuid.NewString()} {
		e.setGrants(owner, id, operator, grant(minecraft, "can_start"), grant(unknown, "can_start")).wantError(404, "not_found")
	}
	e.setGrants(owner, id, operator, grant(minecraft, "can_start"), grant(minecraft)).wantField("items")
	for _, body := range []any{obj{}, obj{"items": nil}} {
		e.do("PUT", path, owner.access, body).wantField("items")
	}
	for _, body := range []any{nil, "text", obj{"items": 5}, obj{"items": list(grant("nope"))}, obj{"items": list(obj{"service_id": minecraft, "can_start": "yes"})}} {
		e.do("PUT", path, owner.access, body).wantError(400, "bad_request")
	}
	if got := e.do("GET", path, owner.access, nil).want(200).json(); !reflect.DeepEqual(got, permissions(grant(minecraft, "can_logs"))) || len(e.auditRows("true")) != before {
		t.Errorf("a rejected list changed something: %v", got)
	}

	// Only operators have permissions of their own.
	for role, userID := range map[string]string{"owner": owner.userID, "admin": e.newMember(id, "admin"), "viewer": e.newMember(id, "viewer")} {
		e.setGrants(owner, id, userID, grant(minecraft, "can_start")).wantError(409, "not_operator")
		if got := e.do("GET", memberPath(id, userID)+"/service-permissions", owner.access, nil).want(200).json(); !reflect.DeepEqual(got, permissions()) {
			t.Errorf("permissions of the %s = %v", role, got)
		}
	}
	e.setGrants(owner, id, uuid.NewString()).wantError(404, "not_found")
	for _, bad := range []string{memberPath("nope", operator), memberPath(id, "nope")} {
		e.do("GET", bad+"/service-permissions", owner.access, nil).wantError(400, "bad_request")
		e.do("PUT", bad+"/service-permissions", owner.access, obj{"items": list()}).wantError(400, "bad_request")
	}
}

// Roles and permissions are read for every request, so that a change needs neither a
// new token nor a wait. The routes that use a service permission come with B-7; until
// then the Authorizer, the only place that decides, answers for them.
func TestChangesApplyToTheNextRequest(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	member := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft := e.service(id, "minecraft", "running")
	e.addMember(id, member, "operator")

	auth := authz.New(repository.New(e.pool))
	serviceID := uuid.MustParse(minecraft)
	wantStart := func(want error) {
		t.Helper()
		err := auth.Can(context.Background(), uuid.MustParse(member.userID), uuid.MustParse(id), authz.ServiceStart, &serviceID)
		if !errors.Is(err, want) {
			t.Errorf("service.start = %v, want %v", err, want)
		}
	}
	wantStart(apperr.ErrForbidden)
	e.setGrants(owner, id, member.userID, grant(minecraft, "can_start")).want(200)
	wantStart(nil)
	e.setGrants(owner, id, member.userID, grant(minecraft, "can_stop")).want(200)
	wantStart(apperr.ErrForbidden)

	listMembers := func() response { return e.do("GET", "/api/v1/servers/"+id+"/members", member.access, nil) }
	setRole := func(role string) {
		t.Helper()
		e.do("PATCH", memberPath(id, member.userID), owner.access, obj{"role": role}).want(200)
	}
	listMembers().wantError(403, "forbidden")
	setRole("admin")
	listMembers().want(200)
	wantStart(nil)
	setRole("viewer")
	listMembers().wantError(403, "forbidden")
	wantStart(apperr.ErrForbidden)
	e.do("DELETE", memberPath(id, member.userID), owner.access, nil).want(204)
	listMembers().wantError(404, "not_found")
	wantStart(apperr.ErrNotFound)
}

// An admin who loses the role while their request waits gets nothing done.
func TestManagersAreCheckedUnderTheLock(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	target := e.newMember(id, "operator")
	minecraft := e.service(id, "minecraft", "running")
	inv := e.createInvite(owner, id, "viewer", 1)
	send := func(method, path string, body any) func() response {
		return func() response { return e.doFrom("192.0.2.61", method, path, admin.access, body) }
	}

	for name, request := range map[string]func() response{
		"change a role":           send("PATCH", memberPath(id, target), obj{"role": "viewer"}),
		"remove a member":         send("DELETE", memberPath(id, target), nil),
		"set service permissions": send("PUT", memberPath(id, target)+"/service-permissions", obj{"items": list(grant(minecraft, "can_start"))}),
		"create an invite":        send("POST", "/api/v1/servers/"+id+"/invites", obj{"role": "viewer"}),
		"revoke an invite":        send("DELETE", "/api/v1/servers/"+id+"/invites/"+inv.id, nil),
	} {
		e.exec(`DELETE FROM server_members WHERE user_id = $1`, admin.userID)
		e.addMember(id, admin, "admin")
		answers := e.race(id, func() response {
			return e.doFrom("192.0.2.60", "PATCH", memberPath(id, admin.userID), owner.access, obj{"role": "operator"})
		}, request)
		answers[0].want(200)
		if answers[1].status != 403 {
			t.Errorf("a demoted admin could still %s: %d %s", name, answers[1].status, answers[1].body)
		}
	}
	if e.roleOf(id, target) != "operator" || e.count(`SELECT count(*) FROM service_permissions`) != 0 ||
		e.count(`SELECT count(*) FROM invite_links`) != 1 || e.count(`SELECT count(*) FROM invite_links WHERE revoked_at IS NULL`) != 1 {
		t.Error("a request of a demoted admin had an effect")
	}
}

// A role change and new permissions for the same member must not leave permissions
// behind that belong to no operator.
func TestServicePermissionsRaceWithRoleChange(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft := e.service(id, "minecraft", "running")
	operator := e.newMember(id, "operator")
	demote := func() response {
		return e.doFrom("192.0.2.60", "PATCH", memberPath(id, operator), owner.access, obj{"role": "viewer"})
	}
	permit := func() response {
		return e.doFrom("192.0.2.61", "PUT", memberPath(id, operator)+"/service-permissions", owner.access, obj{"items": list(grant(minecraft, "can_start"))})
	}

	answers := e.race(id, demote, permit)
	answers[0].want(200)
	answers[1].wantError(409, "not_operator")

	e.do("PATCH", memberPath(id, operator), owner.access, obj{"role": "operator"}).want(200)
	for _, r := range e.race(id, permit, demote) {
		r.want(200)
	}
	if n := e.count(`SELECT count(*) FROM service_permissions`); n != 0 {
		t.Error("a viewer kept service permissions")
	}
}

// Work that cannot be recorded must not happen.
func TestSharingRollsBackWithoutAudit(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	guest := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	operator := e.newMember(id, "operator")
	minecraft := e.service(id, "minecraft", "running")
	inv := e.createInvite(owner, id, "viewer", 1)
	e.exec(`ALTER TABLE audit_logs ADD CONSTRAINT block_writes CHECK (false) NOT VALID`)

	e.do("PATCH", memberPath(id, operator), owner.access, obj{"role": "viewer"}).wantError(500, "internal")
	e.do("DELETE", memberPath(id, operator), owner.access, nil).wantError(500, "internal")
	e.setGrants(owner, id, operator, grant(minecraft, "can_start")).wantError(500, "internal")
	e.do("POST", "/api/v1/servers/"+id+"/invites", owner.access, obj{"role": "viewer"}).wantError(500, "internal")
	e.do("DELETE", "/api/v1/servers/"+id+"/invites/"+inv.id, owner.access, nil).wantError(500, "internal")
	e.accept(guest, inv.code).wantError(500, "internal")

	if e.roleOf(id, operator) != "operator" || e.count(`SELECT count(*) FROM server_members`) != 2 || e.count(`SELECT count(*) FROM service_permissions`) != 0 {
		t.Error("unrecorded work on members was committed")
	}
	if n := e.count(`SELECT count(*) FROM invite_links WHERE used_count = 0 AND revoked_at IS NULL`); n != 1 || e.count(`SELECT count(*) FROM invite_links`) != 1 {
		t.Error("unrecorded work on invites was committed")
	}
}
