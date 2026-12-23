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
	service // only with the matching grant on that service
)

var roles = []authz.Role{authz.RoleOwner, authz.RoleAdmin, authz.RoleOperator, authz.RoleViewer}

// matrix is copied by hand from docs/06-kimlik-ve-yetki.md, columns in the order of
// roles. It must not be derived from the code or the database.
var matrix = []struct {
	permission authz.Permission
	cells      [4]int
}{
	{"server.view", [4]int{yes, yes, yes, yes}},
	{"server.manage", [4]int{yes, no, no, no}},
	{"service.view", [4]int{yes, yes, yes, yes}},
	{"service.start", [4]int{yes, yes, service, no}},
	{"service.stop", [4]int{yes, yes, service, no}},
	{"service.restart", [4]int{yes, yes, service, no}},
	{"logs.read", [4]int{yes, yes, service, no}},
	{"command.history", [4]int{yes, yes, no, no}},
	{"member.manage", [4]int{yes, yes, no, no}},
	{"alert.manage", [4]int{yes, yes, no, no}},
	{"alert.ack", [4]int{yes, yes, yes, no}},
	{"report.view", [4]int{yes, yes, no, no}},
	{"audit.read", [4]int{yes, yes, no, no}},
	{"backup.run", [4]int{yes, yes, no, no}},
	{"ai.summary", [4]int{yes, yes, no, no}},
}

// perService lists the permissions that service_permissions can grant.
var perService = []authz.Permission{"service.start", "service.stop", "service.restart", "logs.read"}

type fixture struct {
	t    *testing.T
	pool *pgxpool.Pool
	auth *authz.Authorizer

	server  uuid.UUID
	members map[authz.Role]uuid.UUID
	// granted carries grants for every member, plain has none, and foreign belongs
	// to another server.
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
	f.exec(`INSERT INTO service_permissions (server_member_id, service_id) SELECT id, $1 FROM server_members WHERE server_id = $2`, f.granted, f.server)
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
				f.grantOnly(perService...) // a grant must change nothing except the "service" cells
				switch row.cells[i] {
				case yes:
					f.grantOnly()
					f.want(user, row.permission, nil, nil)
					f.want(user, row.permission, &f.plain, nil)
				case no:
					f.want(user, row.permission, nil, apperr.ErrForbidden)
					f.want(user, row.permission, &f.granted, apperr.ErrForbidden)
				case service:
					f.want(user, row.permission, nil, apperr.ErrForbidden)
					f.want(user, row.permission, &f.plain, apperr.ErrForbidden)
					f.grantOnly(row.permission)
					f.want(user, row.permission, &f.granted, nil)
					others := slices.DeleteFunc(slices.Clone(perService), func(p authz.Permission) bool { return p == row.permission })
					f.grantOnly(others...)
					f.want(user, row.permission, &f.granted, apperr.ErrForbidden)
				}
			})
		}
	}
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
	operator := f.members[authz.RoleOperator]
	f.want(operator, authz.ServiceStart, &f.granted, apperr.ErrForbidden)
	f.grantOnly(authz.ServiceStart)
	f.want(operator, authz.ServiceStart, &f.granted, nil)
	f.exec(`UPDATE server_members SET role_id = (SELECT id FROM roles WHERE name = 'viewer') WHERE user_id = $1`, operator)
	f.want(operator, authz.ServiceStart, &f.granted, apperr.ErrForbidden) // the leftover grant is ignored
}

// Capabilities must say exactly what Can decides.
func TestCapabilitiesMatchCan(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	ctx := context.Background()
	f.grantOnly(authz.ServiceStop, authz.LogsRead)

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

func TestAssignableRoles(t *testing.T) {
	t.Parallel()
	f := newFixture(t)
	want := map[authz.Role][]authz.Role{
		authz.RoleOwner:    {authz.RoleAdmin, authz.RoleOperator, authz.RoleViewer},
		authz.RoleAdmin:    {authz.RoleOperator, authz.RoleViewer},
		authz.RoleOperator: {},
		authz.RoleViewer:   {},
	}
	assignable := func(role authz.Role) []authz.Role {
		m, err := f.auth.Membership(context.Background(), f.members[role], f.server)
		if err != nil {
			t.Fatal(err)
		}
		for _, other := range append(slices.Clone(roles), "", "root") {
			if m.MayAssign(other) != slices.Contains(m.AssignableRoles(), other) {
				t.Errorf("MayAssign and AssignableRoles disagree for %s giving %q", role, other)
			}
		}
		return m.AssignableRoles()
	}
	for _, role := range roles {
		if got := assignable(role); got == nil || !slices.Equal(got, want[role]) {
			t.Errorf("%s may assign %v, want %v", role, got, want[role])
		}
	}

	f.exec(`DELETE FROM role_permissions WHERE permission_id = (SELECT id FROM permissions WHERE code = 'member.manage')`)
	if got := assignable(authz.RoleOwner); len(got) != 0 {
		t.Errorf("without member.manage = %v, want none", got)
	}
}
