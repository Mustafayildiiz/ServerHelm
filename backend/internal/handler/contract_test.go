package handler_test

import (
	"os"
	"slices"
	"strings"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
)

// contractRoute is an endpoint in docs/11-api-sozlesmesi.md.
type contractRoute struct {
	access handler.Access
	// permission is the cell with the server permission, or "" if the table has none.
	permission string
	paged      bool
}

// contractKey makes a route comparable: the names of path parameters differ.
func contractKey(route string) string {
	return pathParameter.ReplaceAllString(route, "{}")
}

// contract returns the endpoints of both APIs in the document.
func contract(t *testing.T) map[string]contractRoute {
	t.Helper()
	raw, err := os.ReadFile("../../../docs/11-api-sozlesmesi.md")
	if err != nil {
		t.Fatal(err)
	}
	routes := map[string]contractRoute{}
	section, column := "", ""
	for line := range strings.Lines(string(raw)) {
		line = strings.TrimSpace(line)
		if title, ok := strings.CutPrefix(line, "## "); ok {
			section = title
			continue
		}
		cells := strings.Split(line, "|")
		if len(cells) < 4 || section == "Genel (kimliksiz) yollar" {
			continue
		}
		name, second := strings.TrimSpace(cells[1]), strings.TrimSpace(cells[2])
		if name == "Uç" {
			column = second
			continue
		}
		method, path, ok := strings.Cut(strings.Split(name+"``", "`")[1], " ")
		if !ok || !strings.HasPrefix(path, "/") {
			continue
		}
		route := contractRoute{access: handler.AccessVerified, paged: strings.Contains(name, "**(S)**")}
		prefix := "/api/v1"
		switch {
		case column == "İzin":
			route.permission = second
		case column == "Kimlik":
			prefix = "/agent/v1"
			access, known := map[string]handler.Access{
				"yok": handler.AccessPublic, "`Bearer <pairing_secret>`": handler.AccessPairing, "ajan": handler.AccessAgent, "terminal": handler.AccessTerminal,
			}[second]
			if !known {
				t.Errorf("%s: unknown identity %q", name, second)
			}
			route.access = access
		case strings.Contains(section, "(token gerektirmez)"):
			route.access = handler.AccessPublic
		case strings.Contains(name, "**D**"):
			route.access = handler.AccessSignedIn
		}
		key := contractKey(method + " " + prefix + path)
		if _, twice := routes[key]; twice {
			t.Errorf("%s is in the document twice", key)
		}
		routes[key] = route
	}
	return routes
}

// permissionCells are the cells that do not simply name a permission.
var permissionCells = map[string]authz.Permission{
	"üyelik": "", "kendi": "", "doğrulanmış kullanıcı": "", "oturumu açan": "",
	"`service.<action>`": authz.ServiceStart, // the action that the route tests use
	"hâlâ üye **ve** (komutu veren veya `command.history`)": authz.CommandHistory,
}

// TestRoutesMatchContract compares the route tables with the document in both directions.
// TestRoutePermissions proves that the routes ask for the permissions in expectedAccess.
func TestRoutesMatchContract(t *testing.T) {
	t.Parallel()
	api := handler.NewAPI(handler.Config{Clock: clock.System{}})
	documented := contract(t)
	registered := map[string]bool{}
	for _, rt := range slices.Concat(api.Routes(), api.AgentRoutes()) {
		name := rt.Method + " " + rt.Path
		key := contractKey(name)
		registered[key] = true
		want, ok := documented[key]
		if !ok {
			t.Errorf("%s is not in the contract", name)
			continue
		}
		if rt.Access != want.access {
			t.Errorf("%s access = %v, the contract says %v", name, rt.Access, want.access)
		}
		if want.permission == "" {
			continue
		}
		permission, special := permissionCells[want.permission]
		if !special {
			permission = authz.Permission(strings.Trim(want.permission, "`"))
		}
		if got := expectedAccess[name].permission; got != permission {
			t.Errorf("%s permission = %q, the contract says %s", name, got, want.permission)
		}
	}
	for key := range documented {
		if !registered[key] {
			t.Errorf("%s is in the contract, but not a route", key)
		}
	}
}

// Only the lists marked with (S) have pages.
func TestPagesMatchContract(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("owner@serverhelm.test")
	server := e.createServer(owner, "Ev")
	documented := contract(t)
	for _, rt := range e.api.Routes() {
		if rt.Method != "GET" || isStream(rt) {
			continue
		}
		answer := e.do("GET", e.routePath(rt, server), owner.access, nil).want(200).json()
		if _, paged := answer["next_cursor"]; paged != documented[contractKey(rt.Method+" "+rt.Path)].paged {
			t.Errorf("GET %s has pages = %v, the contract says otherwise", rt.Path, paged)
		}
	}
}
