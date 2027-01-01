package handler_test

import (
	"reflect"
	"slices"
	"testing"
	"time"

	"github.com/google/uuid"
)

// configurable is copied by hand from docs/11-api-sozlesmesi.md, in its order.
var configurable = []string{
	"service.start", "service.stop", "service.restart", "logs.read",
	"alert.ack", "alert.manage", "command.history", "report.view", "audit.read", "member.manage",
}

// presets is copied by hand from docs/06-kimlik-ve-yetki.md.
var presets = map[string][]string{
	"admin":    configurable,
	"operator": {"service.start", "service.stop", "service.restart", "logs.read", "alert.ack"},
	"viewer":   {},
}

// scoped gives a permission for the services, or for everything without any.
func scoped(code string, services ...string) obj {
	if len(services) == 0 {
		return obj{"code": code, "scope": "all", "service_ids": list()}
	}
	ids := slices.Clone(services)
	slices.Sort(ids)
	g := obj{"code": code, "scope": "services", "service_ids": list()}
	for _, id := range ids {
		g["service_ids"] = append(g["service_ids"].([]any), id)
	}
	return g
}

// allOf gives the permissions without a limit.
func allOf(codes ...string) []obj {
	out := []obj{}
	for _, code := range codes {
		out = append(out, scoped(code))
	}
	return out
}

func except(codes []string, missing ...string) []string {
	return slices.DeleteFunc(slices.Clone(codes), func(code string) bool { return slices.Contains(missing, code) })
}

// full is what the API answers for the given permissions: all of them, in order.
func full(grants ...obj) []any {
	out := list()
	for _, code := range configurable {
		item := obj{"code": code, "scope": "none", "service_ids": list()}
		for _, g := range grants {
			if g["code"] == code {
				item = g
			}
		}
		out = append(out, item)
	}
	return out
}

func (e *env) setPermissions(by session, serverID, userID, role string, grants ...obj) response {
	e.t.Helper()
	items := list()
	for _, g := range grants {
		items = append(items, g)
	}
	return e.do("PUT", memberPath(serverID, userID)+"/permissions", by.access, obj{"role": role, "grants": items})
}

func (e *env) permissions(by session, serverID, userID string) obj {
	e.t.Helper()
	return e.do("GET", memberPath(serverID, userID)+"/permissions", by.access, nil).want(200).json()
}

func presetList(assignable ...string) []any {
	out := list()
	for _, role := range []string{"admin", "operator", "viewer"} {
		codes := list()
		for _, code := range presets[role] {
			codes = append(codes, code)
		}
		out = append(out, obj{"role": role, "assignable": slices.Contains(assignable, role), "permissions": codes})
	}
	return out
}

func TestMemberPermissions(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	operator := e.newMember(id, "operator")
	if got := e.permissions(owner, id, operator); !reflect.DeepEqual(got["services"], list()) {
		t.Errorf("without services = %v", got["services"])
	}
	minecraft, jellyfin := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "stopped")
	e.service(e.createServer(owner, "Diğer"), "yabancı", "running")

	want := obj{
		"member": e.do("GET", "/api/v1/servers/"+id+"/members", owner.access, nil).want(200).json()["items"].([]any)[1],
		"grants": full(allOf(presets["operator"]...)...), "grantable": full(allOf(configurable...)...),
		"presets": presetList("admin", "operator", "viewer"), "services": list(obj{"id": jellyfin, "name": "jellyfin"}, obj{"id": minecraft, "name": "minecraft"}),
		"terminal": obj{"allowed": false, "can_change": true},
	}
	if got := e.permissions(owner, id, operator); !reflect.DeepEqual(got, want) {
		t.Errorf("at first =\n%v, want\n%v", got, want)
	}

	type step struct {
		name, role string
		grants     []obj
		want       []any
		customized bool
		permitted  float64
		audited    []string
		changes    obj
	}
	for _, tt := range []step{
		{
			"narrowed", "operator", []obj{scoped("service.stop", minecraft, jellyfin), scoped("logs.read", minecraft), scoped("alert.ack")},
			full(scoped("service.stop", minecraft, jellyfin), scoped("logs.read", minecraft), scoped("alert.ack")), true, 2, []string{"member.permissions_changed"},
			obj{
				"service.start": obj{"old": "all", "new": "none"}, "service.stop": obj{"old": "all", "new": list("jellyfin", "minecraft")},
				"service.restart": obj{"old": "all", "new": "none"}, "logs.read": obj{"old": "all", "new": list("minecraft")},
			},
		},
		{
			"the same in other words", "operator",
			[]obj{
				{"code": "service.start", "scope": "none"}, {"code": "service.restart", "scope": "services", "service_ids": list()},
				{"code": "alert.ack", "scope": "all"}, {"code": "logs.read", "scope": "services", "service_ids": list(minecraft, minecraft)},
				{"code": "service.stop", "scope": "services", "service_ids": list(minecraft, jellyfin)},
			},
			full(scoped("service.stop", minecraft, jellyfin), scoped("logs.read", minecraft), scoped("alert.ack")), true, 2, nil, nil,
		},
		{
			"another preset with extras", "viewer", []obj{scoped("report.view"), scoped("service.stop", jellyfin)},
			full(scoped("report.view"), scoped("service.stop", jellyfin)), true, 1, []string{"member.role_changed", "member.permissions_changed"},
			obj{
				"service.stop": obj{"old": list("jellyfin", "minecraft"), "new": list("jellyfin")}, "logs.read": obj{"old": list("minecraft"), "new": "none"},
				"alert.ack": obj{"old": "all", "new": "none"}, "report.view": obj{"old": "none", "new": "all"},
			},
		},
		{"exactly a preset", "admin", allOf(configurable...), full(allOf(configurable...)...), false, 2, []string{"member.role_changed"}, nil},
		{"everything off", "viewer", nil, full(), false, 0, []string{"member.role_changed"}, nil},
	} {
		e.clk.Advance(time.Second)
		got := e.setPermissions(owner, id, operator, tt.role, tt.grants...).want(200).json()
		member := got["member"].(obj)
		if !reflect.DeepEqual(got["grants"], tt.want) || member["role"] != tt.role || member["customized"] != tt.customized || member["permitted_service_count"] != tt.permitted {
			t.Errorf("%s: PUT = %v", tt.name, got)
		}
		if again := e.permissions(owner, id, operator); !reflect.DeepEqual(again, got) {
			t.Errorf("%s: GET =\n%v, want\n%v", tt.name, again, got)
		}
		var actions []string
		for _, row := range e.auditRows("created_at = $1", e.clk.Now()) {
			actions = append(actions, row.Action)
			if row.Action == "member.permissions_changed" && !reflect.DeepEqual(row.Metadata, obj{"member_name": "Zeynep", "role": tt.role, "changes": tt.changes}) {
				t.Errorf("%s: recorded %v", tt.name, row.Metadata)
			}
			if *row.Target != operator || row.Type != "member" || *row.Actor != owner.userID {
				t.Errorf("%s: audit = %+v", tt.name, row)
			}
		}
		slices.Sort(actions)
		slices.Sort(tt.audited)
		if !slices.Equal(actions, tt.audited) {
			t.Errorf("%s: recorded %v, want %v", tt.name, actions, tt.audited)
		}
	}
	// A service row without any permission is not kept.
	if n := e.count(`SELECT count(*) FROM service_permissions`); n != 0 {
		t.Errorf("%d empty rows", n)
	}
}

func TestMemberPermissionsInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	operator := e.newMember(id, "operator")
	minecraft := e.service(id, "minecraft", "running")
	foreign := e.service(e.createServer(owner, "Diğer"), "yabancı", "running")
	before := e.permissions(owner, id, operator)

	for _, grants := range [][]obj{
		{scoped("server.manage")}, {scoped("server.view")}, {scoped("backup.run")}, {scoped("root")}, {scoped("")},
		{scoped("alert.ack"), scoped("alert.ack")}, {scoped("service.stop"), scoped("service.stop", minecraft)},
		{scoped("alert.ack", minecraft)}, {{"code": "alert.ack", "scope": "services", "service_ids": list()}},
		{{"code": "alert.ack", "scope": "some"}}, {{"code": "alert.ack"}},
		{scoped("service.stop", minecraft, foreign)}, {scoped("service.stop", uuid.NewString())},
	} {
		if r := e.setPermissions(owner, id, operator, "viewer", grants...); r.status != 422 {
			t.Errorf("%v = %d %s", grants, r.status, r.body)
		} else {
			r.wantField("grants")
		}
	}
	path := memberPath(id, operator) + "/permissions"
	for _, body := range []obj{{"role": "viewer"}, {"role": "viewer", "grants": nil}} {
		e.do("PUT", path, owner.access, body).wantField("grants")
	}
	for _, role := range []any{"owner", "root", "", nil} {
		e.do("PUT", path, owner.access, obj{"role": role, "grants": list()}).wantField("role")
	}
	for _, body := range []any{nil, "text", obj{"role": 5}, obj{"role": "viewer", "grants": 5}, obj{"role": "viewer", "grants": list(obj{"code": "service.stop", "scope": "services", "service_ids": list("nope")})}} {
		e.do("PUT", path, owner.access, body).wantError(400, "bad_request")
	}
	if got := e.permissions(owner, id, operator); !reflect.DeepEqual(got, before) || len(e.auditRows("action LIKE 'member.%'")) != 0 {
		t.Errorf("a rejected request changed something: %v", got)
	}

	for _, method := range []string{"GET", "PUT"} {
		body := any(nil)
		if method == "PUT" {
			body = obj{"role": "viewer", "grants": list()}
		}
		e.do(method, memberPath(id, owner.userID)+"/permissions", owner.access, body).wantError(409, "owner_protected")
		e.do(method, memberPath(id, uuid.NewString())+"/permissions", owner.access, body).wantError(404, "not_found")
		for _, bad := range []string{memberPath("nope", operator), memberPath(id, "nope")} {
			e.do(method, bad+"/permissions", owner.access, body).wantError(400, "bad_request")
		}
	}
}

// TestPermissionCeiling has an admin with fewer permissions than usual change others.
func TestPermissionCeiling(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft, jellyfin := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "stopped")
	e.addMember(id, admin, "admin")

	// They hold everything but the audit log, and stop only minecraft.
	own := append(allOf(except(configurable, "audit.read", "service.stop")...), scoped("service.stop", minecraft))
	e.setPermissions(owner, id, admin.userID, "admin", own...).want(200)
	limit := append(allOf(except(configurable, "audit.read", "service.stop", "member.manage")...), scoped("service.stop", minecraft))

	target := e.newMember(id, "viewer")
	got := e.permissions(admin, id, target)
	if !reflect.DeepEqual(got["grantable"], full(limit...)) || !reflect.DeepEqual(got["presets"], presetList("viewer")) || got["member"].(obj)["can_edit"] != true {
		t.Errorf("as a limited admin = %v", got)
	}
	server := e.serverJSON(admin, id)
	if !reflect.DeepEqual(server["assignable_roles"], list("viewer")) {
		t.Errorf("assignable_roles = %v", server["assignable_roles"])
	}

	// Up to the limit everything goes, and nothing beyond it.
	e.setPermissions(admin, id, target, "viewer", limit...).want(200)
	for _, g := range []obj{scoped("audit.read"), scoped("member.manage"), scoped("service.stop"), scoped("service.stop", jellyfin), scoped("service.stop", minecraft, jellyfin)} {
		e.setPermissions(admin, id, target, "viewer", g).wantError(403, "permission_ceiling")
	}
	for _, role := range []string{"admin", "operator"} {
		e.setPermissions(admin, id, target, role).wantError(403, "role_ceiling")
		e.do("PATCH", memberPath(id, target), admin.access, obj{"role": role}).wantError(403, "role_ceiling")
		e.do("POST", "/api/v1/servers/"+id+"/invites", admin.access, obj{"role": role}).wantError(403, "role_ceiling")
	}
	e.do("POST", "/api/v1/servers/"+id+"/invites", admin.access, obj{"role": "viewer"}).want(201)
	if got := e.permissions(owner, id, target); !reflect.DeepEqual(got["grants"], full(limit...)) || got["member"].(obj)["role"] != "viewer" {
		t.Errorf("after rejected changes = %v", got)
	}

	// An operator who holds no more than the admin can be edited and keeps the preset,
	// although the admin may not give it to anyone.
	operator := e.newMember(id, "operator")
	e.setPermissions(owner, id, operator, "operator", scoped("service.stop", minecraft)).want(200)
	e.setPermissions(admin, id, operator, "operator", scoped("service.start")).want(200)
	e.do("PATCH", memberPath(id, operator), admin.access, obj{"role": "operator"}).want(200)
	e.setGrants(admin, id, operator, grant(minecraft, "can_stop")).want(200)
	e.setGrants(admin, id, operator, grant(jellyfin, "can_stop")).wantError(403, "permission_ceiling")

	// Whoever holds more is out of reach, also for taking something away.
	for name, held := range map[string][]obj{
		"another service": {scoped("service.stop", jellyfin)}, "all services": {scoped("service.stop")},
		"the audit log": {scoped("audit.read")}, "member management": {scoped("member.manage")},
	} {
		e.setPermissions(owner, id, operator, "operator", held...).want(200)
		got := e.permissions(admin, id, operator)
		if got["member"].(obj)["can_edit"] != false || !reflect.DeepEqual(got["grantable"], full()) || !reflect.DeepEqual(got["presets"], presetList()) {
			t.Errorf("with %s = %v", name, got)
		}
		e.setPermissions(admin, id, operator, "operator").wantError(403, "role_ceiling")
		e.setGrants(admin, id, operator).wantError(403, "role_ceiling")
		e.do("PATCH", memberPath(id, operator), admin.access, obj{"role": "viewer"}).wantError(403, "role_ceiling")
		e.do("DELETE", memberPath(id, operator), admin.access, nil).wantError(403, "role_ceiling")
		if got := e.permissions(owner, id, operator); !reflect.DeepEqual(got["grants"], full(held...)) {
			t.Errorf("with %s: changed to %v", name, got["grants"])
		}
	}

	// Nobody changes themselves, and only the owner makes managers.
	if got := e.permissions(admin, id, admin.userID); got["member"].(obj)["can_edit"] != false || !reflect.DeepEqual(got["grants"], full(own...)) {
		t.Errorf("own permissions = %v", got)
	}
	e.setPermissions(admin, id, admin.userID, "admin", limit...).wantError(403, "role_ceiling")
	e.setPermissions(owner, id, target, "viewer", scoped("member.manage")).want(200)
	if got := e.permissions(owner, id, target); got["member"].(obj)["can_edit"] != true {
		t.Errorf("the owner cannot edit a manager: %v", got)
	}
}

// The target may get more while the admin's request waits.
func TestPermissionsRaceWithMoreForTheTarget(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.addMember(id, admin, "admin")
	target := e.newMember(id, "viewer")
	put := func(by session, ip string, grants ...any) func() response {
		return func() response {
			return e.doFrom(ip, "PUT", memberPath(id, target)+"/permissions", by.access, obj{"role": "viewer", "grants": grants})
		}
	}
	answers := e.race(id, put(owner, "192.0.2.60", scoped("member.manage")), put(admin, "192.0.2.61", scoped("report.view")))
	answers[0].want(200)
	answers[1].wantError(403, "role_ceiling")
	if got := e.permissions(owner, id, target); !reflect.DeepEqual(got["grants"], full(scoped("member.manage"))) {
		t.Errorf("grants = %v", got["grants"])
	}
}

// A member who holds less keeps only the invites for presets that they could still give.
func TestLessPermissionsRevokeInvites(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	admin := e.registerVerified("b@serverhelm.test")
	guest := e.registerVerified("c@serverhelm.test")
	id := e.createServer(owner, "Ev")
	e.addMember(id, admin, "admin")
	target := e.newMember(id, "viewer")
	e.setPermissions(admin, id, target, "viewer", scoped("service.stop"), scoped("report.view")).want(200)
	forOperator, forViewer, owners := e.createInvite(admin, id, "operator", 1), e.createInvite(admin, id, "viewer", 1), e.createInvite(owner, id, "operator", 1)

	usable := func(want ...invite) {
		t.Helper()
		for _, inv := range []invite{forOperator, forViewer, owners} {
			if slices.Contains(want, inv) {
				e.preview(guest, inv.code).want(200)
			} else {
				e.preview(guest, inv.code).wantError(410, "invite_revoked")
			}
		}
		e.clk.Advance(time.Minute)
	}
	e.setPermissions(owner, id, admin.userID, "admin", allOf(except(configurable, "audit.read")...)...).want(200)
	usable(forOperator, forViewer, owners) // no operator has the audit log
	e.setPermissions(owner, id, admin.userID, "admin", allOf(except(configurable, "service.stop")...)...).want(200)
	usable(forViewer, owners)
	e.setPermissions(owner, id, admin.userID, "admin", allOf(except(configurable, "member.manage")...)...).want(200)
	usable(owners)

	if rows := e.auditRows("action = 'invite.revoked'"); len(rows) != 2 || *rows[0].Target != forOperator.id || *rows[1].Target != forViewer.id {
		t.Errorf("audit = %+v", rows)
	}
	// What they gave to others stays.
	if got := e.permissions(owner, id, target); !reflect.DeepEqual(got["grants"], full(scoped("service.stop"), scoped("report.view"))) {
		t.Errorf("the target now holds %v", got["grants"])
	}
}

// A single permission opens its endpoint for a member whose preset does not have it.
func TestCustomizedPermissionsWorkEverywhere(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	member := e.registerVerified("b@serverhelm.test")
	id := e.createServer(owner, "Ev")
	minecraft, jellyfin := e.service(id, "minecraft", "running"), e.service(id, "jellyfin", "stopped")
	e.accept(member, e.createInvite(owner, id, "viewer", 1).code).want(200)

	for code, path := range map[string]string{
		"report.view": "/api/v1/servers/" + id + "/reports?days=7", "audit.read": "/api/v1/servers/" + id + "/audit-logs", "member.manage": "/api/v1/servers/" + id + "/members",
	} {
		e.setPermissions(owner, id, member.userID, "viewer").want(200)
		e.do("GET", path, member.access, nil).wantError(403, "forbidden")
		e.setPermissions(owner, id, member.userID, "viewer", scoped(code)).want(200)
		e.do("GET", path, member.access, nil).want(200)
		if got := e.serverJSON(member, id); got["my_role"] != "viewer" || !reflect.DeepEqual(got["capabilities"], list("server.view", "service.view", code)) {
			t.Errorf("%s: capabilities = %v", code, got["capabilities"])
		}
	}
	e.setPermissions(owner, id, member.userID, "viewer", scoped("logs.read", minecraft)).want(200)
	e.command(member, minecraft, "logs_tail").want(202)
	e.command(member, jellyfin, "logs_tail").wantError(403, "forbidden")
	e.command(member, minecraft, "stop").wantError(403, "forbidden")

	// Whoever joins gets exactly the preset.
	operator := e.registerVerified("c@serverhelm.test")
	e.accept(operator, e.createInvite(owner, id, "operator", 1).code).want(200)
	if got := e.permissions(owner, id, operator.userID); !reflect.DeepEqual(got["grants"], full(allOf(presets["operator"]...)...)) || got["member"].(obj)["customized"] != false {
		t.Errorf("a new operator holds %v", got["grants"])
	}
}
