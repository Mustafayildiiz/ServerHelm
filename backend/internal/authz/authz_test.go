package authz_test

import (
	"context"
	"errors"
	"slices"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/testdb"
)

const (
	yes = iota
	no
)

var roles = []authz.Role{authz.RoleOwner, authz.RoleAdmin, authz.RoleOperator, authz.RoleViewer}

// matrix holds the presets, copied by hand from docs/06-kimlik-ve-yetki.md, columns in the
// order of roles. It must not be derived from the code or the database.
var matrix = []struct {
	permission authz.Permission
	cells      [4]int
}{
	{"server.view", [4]int{yes, yes, yes, yes}},
	{"server.manage", [4]int{yes, no, no, no}},
	{"service.view", [4]int{yes, yes, yes, yes}},
	{"service.start", [4]int{yes, yes, yes, no}},
	{"service.stop", [4]int{yes, yes, yes, no}},
	{"service.restart", [4]int{yes, yes, yes, no}},
	{"logs.read", [4]int{yes, yes, yes, no}},
	{"command.history", [4]int{yes, yes, no, no}},
	{"member.manage", [4]int{yes, yes, no, no}},
	{"terminal.open", [4]int{yes, no, no, no}},
	{"alert.manage", [4]int{yes, yes, no, no}},
	{"alert.ack", [4]int{yes, yes, yes, no}},
	{"report.view", [4]int{yes, yes, no, no}},
	{"audit.read", [4]int{yes, yes, no, no}},
	{"backup.run", [4]int{yes, no, no, no}},
	{"ai.summary", [4]int{yes, no, no, no}},
}

// configurable lists the permissions that can be given to a member, in the order of docs/11.
var configurable = []authz.Permission{
	"service.start", "service.stop", "service.restart", "logs.read",
	"alert.ack", "alert.manage", "command.history", "report.view", "audit.read", "member.manage",
}

// perService lists the permissions that service_permissions can grant.
var perService = []authz.Permission{"service.start", "service.stop", "service.restart", "logs.read"}

type fixture struct {
	t    *testing.T
	pool *pgxpool.Pool
	auth *authz.Authorizer

	server  uuid.UUID
	members map[authz.Role]uuid.UUID
	// granted carries a row of selected permissions for every member except the owner,
	// plain has none, and foreign belongs to another server.
	granted, plain, foreign uuid.UUID
}

func newFixture(t *testing.T) *fixture {
	t.Helper()
	pool := testdb.Open(t)
	f := &fixture{t: t, pool: pool, auth: authz.New(repository.New(pool)), members: map[authz.Role]uuid.UUID{}}
	for _, role := range roles {
		f.members[role] = f.user()
	}
	f.server = f.newServer(f.members[authz.RoleOwner])
	for _, role := range roles[1:] {
		f.join(f.server, f.members[role], role)
	}
	f.granted, f.plain = f.service(f.server), f.service(f.server)
	f.foreign = f.service(f.newServer(f.user()))
	f.exec(`INSERT INTO service_permissions (server_member_id, service_id) SELECT id, $1 FROM server_members WHERE server_id = $2 AND user_id <> $3`, f.granted, f.server, f.members[authz.RoleOwner])
	return f
}

func (f *fixture) exec(sql string, args ...any) {
	f.t.Helper()
	if _, err := f.pool.Exec(context.Background(), sql, args...); err != nil {
		f.t.Fatalf("%s: %v", sql, err)
	}
}

func (f *fixture) user() uuid.UUID {
	f.t.Helper()
	id := uuid.New()
	f.exec(`INSERT INTO users (id, email, password_hash, display_name) VALUES ($1, $2, 'h', 'User')`, id, id.String()+"@serverhelm.test")
	return id
}

func (f *fixture) newServer(owner uuid.UUID) uuid.UUID {
	f.t.Helper()
	id := uuid.New()
	f.exec(`INSERT INTO servers (id, name, owner_id) VALUES ($1, 'Server', $2)`, id, owner)
	f.join(id, owner, authz.RoleOwner)
	return id
}

func (f *fixture) join(server, user uuid.UUID, role authz.Role) {
	f.t.Helper()
	f.exec(`INSERT INTO server_members (server_id, user_id, role_id) SELECT $1, $2, id FROM roles WHERE name = $3`, server, user, string(role))
	if role == authz.RoleOwner {
		return
	}
	f.exec(`INSERT INTO member_permissions (server_member_id, permission_id)
		SELECT m.id, rp.permission_id FROM server_members m JOIN role_permissions rp ON rp.role_id = m.role_id JOIN permissions p ON p.id = rp.permission_id
		WHERE m.server_id = $1 AND m.user_id = $2 AND p.code = ANY($3)`, server, user, codes(configurable))
}

func codes(permissions []authz.Permission) []string {
	out := []string{}
	for _, p := range permissions {
		out = append(out, string(p))
	}
	return out
}

// hold gives a member exactly the given permissions on the whole server.
func (f *fixture) hold(user uuid.UUID, permissions ...authz.Permission) {
	f.t.Helper()
	f.exec(`DELETE FROM member_permissions WHERE server_member_id IN (SELECT id FROM server_members WHERE user_id = $1)`, user)
	f.exec(`INSERT INTO member_permissions (server_member_id, permission_id)
		SELECT m.id, p.id FROM server_members m, permissions p WHERE m.user_id = $1 AND p.code = ANY($2)`, user, codes(permissions))
}

func (f *fixture) service(server uuid.UUID) uuid.UUID {
	f.t.Helper()
	id := uuid.New()
	f.exec(`INSERT INTO services (id, server_id, external_ref, name, kind, image, status) VALUES ($1, $2, $3, 'service', 'container', 'image', 'running')`, id, server, id.String())
	return id
}

// grantOnly sets the flags of the granted service to exactly the given permissions.
func (f *fixture) grantOnly(permissions ...authz.Permission) {
	f.t.Helper()
	on := func(p authz.Permission) bool { return slices.Contains(permissions, p) }
	f.exec(`UPDATE service_permissions SET can_start = $1, can_stop = $2, can_restart = $3, can_logs = $4`,
		on("service.start"), on("service.stop"), on("service.restart"), on("logs.read"))
}

func (f *fixture) want(user uuid.UUID, permission authz.Permission, serviceID *uuid.UUID, want error) {
	f.t.Helper()
	err := f.auth.Can(context.Background(), user, f.server, permission, serviceID)
	if !errors.Is(err, want) {
		f.t.Errorf("%s (service %v) = %v, want %v", permission, serviceID, err, want)
	}
}

func TestMatrix(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	if len(matrix) != 15 {
		t.Fatalf("matrix has %d permissions, want 15", len(matrix))
	}

	for _, row := range matrix {
		for i, role := range roles {
			t.Run(string(row.permission)+"/"+string(role), func(t *testing.T) {
				f.t = t
				user := f.members[role]
				switch row.cells[i] {
				case yes:
					f.want(user, row.permission, nil, nil)
					f.want(user, row.permission, &f.plain, nil)
				case no:
					f.want(user, row.permission, nil, apperr.ErrForbidden)
					f.want(user, row.permission, &f.granted, apperr.ErrForbidden)
				}
			})
		}
	}
}

// Each permission works alone and decides nothing else, whatever the role is called.
func TestEachPermissionAlone(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	everyone := []authz.Permission{"server.view", "service.view"}
	for _, role := range roles[1:] {
		user := f.members[role]
		for _, given := range configurable {
			f.hold(user, given)
			for _, row := range matrix {
				want := error(apperr.ErrForbidden)
				if row.permission == given || slices.Contains(everyone, row.permission) {
					want = nil
				}
				f.want(user, row.permission, nil, want)
				f.want(user, row.permission, &f.plain, want)
			}
		}
		f.hold(user)
		for _, given := range perService {
			f.grantOnly(given)
			for _, row := range matrix {
				want := error(apperr.ErrForbidden)
				if slices.Contains(everyone, row.permission) {
					want = nil
				}
				f.want(user, row.permission, nil, want)
				f.want(user, row.permission, &f.plain, want)
				if row.permission == given {
					want = nil
				}
				f.want(user, row.permission, &f.granted, want)
			}
		}
		f.grantOnly()
	}

	// Rows that nobody can create through the API give nothing.
	f.hold(f.members[authz.RoleAdmin], "server.manage", "backup.run", "ai.summary")
	for _, p := range []authz.Permission{"server.manage", "backup.run", "ai.summary"} {
		f.want(f.members[authz.RoleAdmin], p, nil, apperr.ErrForbidden)
	}
	// The owner does not depend on any row.
	f.exec(`DELETE FROM role_permissions`)
	for _, row := range matrix {
		f.want(f.members[authz.RoleOwner], row.permission, &f.plain, nil)
	}
}

func TestAllServicesIncludesLaterOnes(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	all, selected := f.members[authz.RoleOperator], f.members[authz.RoleViewer]
	f.grantOnly(authz.ServiceStop)
	later := f.service(f.server)
	f.want(all, authz.ServiceStop, &later, nil)
	f.want(selected, authz.ServiceStop, &f.granted, nil)
	f.want(selected, authz.ServiceStop, &later, apperr.ErrForbidden)
}

func TestMatrixCoversDatabase(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	stored, err := repository.New(pool).ListPermissions(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	var got, want []string
	for _, p := range stored {
		got = append(got, p.Code)
	}
	for _, row := range matrix {
		want = append(want, string(row.permission))
	}
	slices.Sort(got)
	slices.Sort(want)
	if !slices.Equal(got, want) {
		t.Errorf("permissions table = %v, matrix = %v", got, want)
	}
}

func TestNotFoundHidesExistence(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	ctx := context.Background()
	outsider, owner, unknown := f.user(), f.members[authz.RoleOwner], uuid.New()
	for _, row := range matrix {
		f.want(outsider, row.permission, nil, apperr.ErrNotFound)
		f.want(outsider, row.permission, &f.granted, apperr.ErrNotFound)
		// Not even the owner reaches a service through the wrong server.
		f.want(owner, row.permission, &f.foreign, apperr.ErrNotFound)
		f.want(owner, row.permission, &unknown, apperr.ErrNotFound)
		if err := f.auth.Can(ctx, owner, unknown, row.permission, nil); !errors.Is(err, apperr.ErrNotFound) {
			t.Errorf("unknown server: %v", err)
		}
	}
	f.want(owner, "no.such.permission", nil, apperr.ErrForbidden)

	// servers.owner_id is informational; only the membership counts.
	f.exec(`DELETE FROM server_members WHERE user_id = $1`, owner)
	f.want(owner, authz.ServerView, nil, apperr.ErrNotFound)
}

func TestChangesApplyImmediately(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	viewer := f.members[authz.RoleViewer]
	f.want(viewer, authz.ServiceStart, &f.granted, apperr.ErrForbidden)
	f.grantOnly(authz.ServiceStart)
	f.want(viewer, authz.ServiceStart, &f.granted, nil)
	f.grantOnly()
	f.want(viewer, authz.ServiceStart, &f.granted, apperr.ErrForbidden)
	f.hold(viewer, authz.ServiceStart)
	f.want(viewer, authz.ServiceStart, &f.granted, nil)
	f.hold(viewer)
	f.want(viewer, authz.ServiceStart, &f.granted, apperr.ErrForbidden)
}

// Capabilities must say exactly what Can decides.
func TestCapabilitiesMatchCan(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	ctx := context.Background()
	f.grantOnly(authz.ServiceStop, authz.LogsRead)
	f.hold(f.members[authz.RoleOperator], authz.ServiceStart, authz.AlertAck)

	for _, role := range roles {
		user := f.members[role]
		var serverWide []authz.Permission
		for _, row := range matrix {
			if f.auth.Can(ctx, user, f.server, row.permission, nil) == nil {
				serverWide = append(serverWide, row.permission)
			}
		}

		m, err := f.auth.Membership(ctx, user, f.server)
		if err != nil {
			t.Fatal(err)
		}
		if m.Role != role || m.ServerID != f.server {
			t.Errorf("membership = %+v, want role %s", m, role)
		}
		if !slices.Equal(m.Capabilities(), serverWide) {
			t.Errorf("%s capabilities = %v, want %v", role, m.Capabilities(), serverWide)
		}

		got, err := f.auth.ServiceCapabilities(ctx, user, f.server, []uuid.UUID{f.granted, f.plain, f.foreign})
		if err != nil {
			t.Fatal(err)
		}
		if len(got) != 2 {
			t.Errorf("%s: services = %v, want the two on this server", role, got)
		}
		for _, id := range []uuid.UUID{f.granted, f.plain} {
			var want []authz.Permission
			for _, p := range perService {
				if f.auth.Can(ctx, user, f.server, p, &id) == nil {
					want = append(want, p)
				}
			}
			if got[id] == nil || !slices.Equal(got[id], want) { // nil would be sent as null
				t.Errorf("%s service capabilities = %v, want %v", role, got[id], want)
			}
		}
	}

	if _, err := f.auth.ServiceCapabilities(ctx, f.user(), f.server, []uuid.UUID{f.granted}); !errors.Is(err, apperr.ErrNotFound) {
		t.Errorf("outsider: %v", err)
	}
}

// manager loads what a user may do to other members.
func (f *fixture) manager(user uuid.UUID) authz.Manager {
	f.t.Helper()
	m, err := f.auth.Manager(context.Background(), user, f.server)
	if err != nil {
		f.t.Fatal(err)
	}
	return m
}

func TestAssignableRoles(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	admin := f.members[authz.RoleAdmin]
	without := func(missing ...authz.Permission) []authz.Permission {
		return slices.DeleteFunc(slices.Clone(configurable), func(p authz.Permission) bool { return slices.Contains(missing, p) })
	}
	check := func(name string, user uuid.UUID, want ...authz.Role) {
		t.Helper()
		m := f.manager(user)
		if m.Assignable == nil || !slices.Equal(m.Assignable, want) {
			t.Errorf("%s may assign %v, want %v", name, m.Assignable, want)
		}
		for _, role := range append(slices.Clone(roles), "", "root") {
			if m.MayAssign(role) != slices.Contains(want, role) {
				t.Errorf("%s: MayAssign(%q) = %v", name, role, m.MayAssign(role))
			}
		}
	}
	check("the owner", f.members[authz.RoleOwner], authz.RoleAdmin, authz.RoleOperator, authz.RoleViewer)
	check("an admin", admin, authz.RoleOperator, authz.RoleViewer)
	check("an operator", f.members[authz.RoleOperator])
	check("a viewer", f.members[authz.RoleViewer])

	f.hold(admin, without(authz.AuditRead)...)
	check("without something no operator has", admin, authz.RoleOperator, authz.RoleViewer)
	for _, needed := range []authz.Permission{"service.start", "service.stop", "service.restart", "logs.read", "alert.ack"} {
		f.hold(admin, without(needed)...)
		f.grantOnly(perService...) // selected services do not make up for all of them
		check("without "+string(needed), admin, authz.RoleViewer)
	}
	f.hold(admin, without(authz.MemberManage)...)
	check("without member.manage", admin)
	f.hold(f.members[authz.RoleViewer], authz.MemberManage)
	check("a viewer who manages members", f.members[authz.RoleViewer], authz.RoleViewer)
}

// TestWithin covers the comparison that every limit is made of.
func TestWithin(t *testing.T) {
	t.Parallel()
	a, b, c := uuid.New(), uuid.New(), uuid.New()
	stop := func(s authz.Scope) authz.Grants { return authz.Grants{authz.ServiceStop: s} }
	some := func(ids ...uuid.UUID) authz.Grants { return stop(authz.SelectedServices(ids)) }
	for _, tt := range []struct {
		name         string
		small, large authz.Grants
		within, back bool
	}{
		{"nothing in nothing", authz.Grants{}, authz.Grants{}, true, true},
		{"an empty scope is nothing", some(), authz.Grants{}, true, true},
		{"nothing in all", authz.Grants{}, stop(authz.AllServices()), true, false},
		{"some in all", some(a, b), stop(authz.AllServices()), true, false},
		{"some in more", some(b, a), some(a, b, c), true, false},
		{"same in another order", some(b, a, a), some(a, b), true, true},
		{"overlap", some(a, b), some(b, c), false, false},
		{"another permission", authz.Grants{authz.ServiceStart: authz.AllServices()}, stop(authz.AllServices()), false, false},
	} {
		if got, back := tt.small.Within(tt.large), tt.large.Within(tt.small); got != tt.within || back != tt.back {
			t.Errorf("%s: within = %v and back = %v, want %v and %v", tt.name, got, back, tt.within, tt.back)
		}
		if got := tt.small.Equal(tt.large); got != (tt.within && tt.back) {
			t.Errorf("%s: equal = %v", tt.name, got)
		}
	}
}
