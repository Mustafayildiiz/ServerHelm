package handler_test

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"reflect"
	"regexp"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/longpoll"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/mail"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/testdb"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/web"
)

const (
	testPassword = "correct horse battery"
	testBaseURL  = "https://serverhelm.test"
	// testCleanupBatch is so small that a few rows need several batches.
	testCleanupBatch = 2
)

// outbox records messages instead of sending them.
type outbox struct {
	mu   sync.Mutex
	sent []mail.Message
	err  error
}

func (o *outbox) Send(_ context.Context, msg mail.Message) error {
	o.mu.Lock()
	defer o.mu.Unlock()
	if o.err != nil {
		return o.err
	}
	o.sent = append(o.sent, msg)
	return nil
}

// manualQueue holds background tasks until the test runs them, which shows what
// a request did before answering.
type manualQueue struct {
	mu    sync.Mutex
	tasks []func(context.Context) error
}

func (q *manualQueue) Submit(_ string, run func(context.Context) error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.tasks = append(q.tasks, run)
}

func (q *manualQueue) pending() int {
	q.mu.Lock()
	defer q.mu.Unlock()
	return len(q.tasks)
}

type env struct {
	t         *testing.T
	pool      *pgxpool.Pool
	clk       *clock.Fake
	outbox    *outbox
	queue     *manualQueue
	polls     *longpoll.Hub
	agents    *service.Agents
	services  *service.Services
	commands  *service.Commands
	terminals *service.Terminals
	metrics   *service.Metrics
	alerts    *service.Alerts
	phones    *phones
	pushes    *service.Pushes
	cleanup   *service.Cleanup
	api       *handler.API
	server    http.Handler
	logs      *bytes.Buffer
	nextIP    int
}

func newEnv(t *testing.T) *env {
	t.Helper()
	e := &env{
		t:      t,
		pool:   testdb.Open(t),
		clk:    clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC)),
		outbox: &outbox{},
		queue:  &manualQueue{},
		phones: &phones{fail: map[string]error{}},
		logs:   &bytes.Buffer{},
	}
	access, err := token.NewAccessTokens("test-jwt-secret", 15*time.Minute, e.clk)
	if err != nil {
		t.Fatal(err)
	}
	codes, err := token.NewCodeHasher("test-pepper")
	if err != nil {
		t.Fatal(err)
	}
	store := repository.NewStore(e.pool)
	accounts, err := service.NewAccounts(service.AccountsConfig{
		Store:           store,
		Clock:           e.clk,
		AccessTokens:    access,
		Codes:           codes,
		Mailer:          e.outbox,
		Background:      e.queue,
		PublicBaseURL:   testBaseURL + "/",
		RefreshTokenTTL: 30 * 24 * time.Hour,
	})
	if err != nil {
		t.Fatal(err)
	}
	e.polls = longpoll.NewHub(e.clk)
	e.agents, err = service.NewAgents(service.AgentsConfig{
		Store: store, Clock: e.clk, Codes: codes, Polls: e.polls, OfflineAfter: 90 * time.Second,
	})
	if err != nil {
		t.Fatal(err)
	}
	members, err := service.NewMembers(service.MembersConfig{Store: store, Clock: e.clk, Codes: codes, PublicBaseURL: testBaseURL + "/"})
	if err != nil {
		t.Fatal(err)
	}
	e.services = service.NewServices(store, e.clk)
	e.commands, err = service.NewCommands(service.CommandsConfig{
		Store: store, Clock: e.clk, Polls: e.polls, TTL: 5 * time.Minute, ExecTimeout: 120 * time.Second,
	})
	if err != nil {
		t.Fatal(err)
	}
	e.terminals = service.NewTerminals(store, e.clk, e.polls, slog.New(slog.NewJSONHandler(e.logs, nil)))
	t.Cleanup(e.terminals.Close)
	e.metrics = service.NewMetrics(store, e.clk)
	e.alerts, err = service.NewAlerts(store, e.clk, 90*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	e.pushes = service.NewPushes(store, e.clk, e.phones)
	e.cleanup, err = service.NewCleanup(store, e.clk, testCleanupBatch)
	if err != nil {
		t.Fatal(err)
	}
	e.api = handler.NewAPI(handler.Config{
		Accounts: accounts, Servers: service.NewServers(store, e.clk, e.polls), Agents: e.agents, Members: members,
		Services: e.services, Commands: e.commands, Metrics: e.metrics, Alerts: e.alerts,
		Notifications: service.NewNotifications(store, e.clk), Audit: service.NewAudit(store, e.clk),
		Reports: service.NewReports(store, e.clk), Terminals: e.terminals, Clock: e.clk,
	})
	pages, err := web.New(web.Config{PublicBaseURL: testBaseURL + "/", AndroidPackage: "com.serverhelm.app"})
	if err != nil {
		t.Fatal(err)
	}
	mux := http.NewServeMux()
	e.api.Register(mux)
	pages.Register(mux)
	logger := slog.New(slog.NewJSONHandler(e.logs, nil))
	e.server = httpx.RequestID(httpx.AccessLog(logger, e.clk, false)(httpx.Recover(logger)(mux)))
	return e
}

type response struct {
	t      *testing.T
	status int
	header http.Header
	body   []byte
}

// do sends a request from a fresh IP, so IP limits only matter where tested.
func (e *env) do(method, path, bearer string, body any) response {
	e.t.Helper()
	e.nextIP++
	return e.doFrom(fmt.Sprintf("10.0.%d.%d", e.nextIP/250, e.nextIP%250+1), method, path, bearer, body)
}

func (e *env) doFrom(ip, method, path, bearer string, body any) response {
	e.t.Helper()
	return e.doContext(context.Background(), ip, method, path, bearer, body)
}

func (e *env) doContext(ctx context.Context, ip, method, path, bearer string, body any) response {
	e.t.Helper()
	var rd io.Reader
	if body != nil {
		raw, err := json.Marshal(body)
		if err != nil {
			e.t.Fatal(err)
		}
		rd = bytes.NewReader(raw)
	}
	req := httptest.NewRequestWithContext(ctx, method, path, rd)
	req.RemoteAddr = ip + ":1234"
	if bearer != "" {
		req.Header.Set("Authorization", "Bearer "+bearer)
	}
	rec := httptest.NewRecorder()
	e.server.ServeHTTP(rec, req)
	return response{t: e.t, status: rec.Code, header: rec.Header(), body: rec.Body.Bytes()}
}

type obj = map[string]any

func (r response) json() obj {
	r.t.Helper()
	var v obj
	if err := json.Unmarshal(r.body, &v); err != nil {
		r.t.Fatalf("response is not JSON: %q", r.body)
	}
	return v
}

func (r response) want(status int) response {
	r.t.Helper()
	if r.status != status {
		r.t.Fatalf("status = %d, want %d; body %s", r.status, status, r.body)
	}
	return r
}

func (r response) wantError(status int, code string) obj {
	r.t.Helper()
	r.want(status)
	e, _ := r.json()["error"].(obj)
	if e["code"] != code {
		r.t.Fatalf("error code = %v, want %s", e["code"], code)
	}
	return e
}

func (r response) wantField(field string) {
	r.t.Helper()
	fields, _ := r.wantError(422, "validation_failed")["fields"].(obj)
	if _, ok := fields[field]; !ok || len(fields) != 1 {
		r.t.Fatalf("fields = %v, want only %q", fields, field)
	}
}

type session struct {
	access, refresh, userID string
}

func (r response) session(status int) session {
	r.t.Helper()
	v := r.want(status).json()
	user, _ := v["user"].(obj)
	s := session{}
	s.access, _ = v["access_token"].(string)
	s.refresh, _ = v["refresh_token"].(string)
	s.userID, _ = user["id"].(string)
	if s.access == "" || s.refresh == "" || s.userID == "" {
		r.t.Fatalf("incomplete AuthResponse: %s", r.body)
	}
	return s
}

// runBackground executes queued tasks and returns the messages they sent.
func (e *env) runBackground() []mail.Message {
	e.t.Helper()
	e.queue.mu.Lock()
	tasks := e.queue.tasks
	e.queue.tasks = nil
	e.queue.mu.Unlock()
	e.outbox.sent = nil
	for _, run := range tasks {
		if err := run(context.Background()); err != nil && e.outbox.err == nil {
			e.t.Fatalf("background task: %v", err)
		}
	}
	return e.outbox.sent
}

var (
	codeInMail = regexp.MustCompile(`(?m)^(\d{3}) (\d{3})$`)
	linkInMail = regexp.MustCompile(regexp.QuoteMeta(testBaseURL) + `/sifirla/([A-Za-z0-9_-]+)`)
)

func (e *env) mailedCode(to string) string {
	e.t.Helper()
	sent := e.runBackground()
	if len(sent) != 1 || sent[0].To != to {
		e.t.Fatalf("sent = %+v, want one mail to %s", sent, to)
	}
	m := codeInMail.FindStringSubmatch(sent[0].Text)
	if m == nil {
		e.t.Fatalf("no code in mail: %s", sent[0].Text)
	}
	return m[1] + m[2]
}

func (e *env) mailedResetToken(to string) string {
	e.t.Helper()
	sent := e.runBackground()
	if len(sent) != 1 || sent[0].To != to {
		e.t.Fatalf("sent = %+v, want one mail to %s", sent, to)
	}
	m := linkInMail.FindStringSubmatch(sent[0].Text)
	if m == nil {
		e.t.Fatalf("no link in mail: %s", sent[0].Text)
	}
	return m[1]
}

func (e *env) register(email string) session {
	e.t.Helper()
	return e.do("POST", "/api/v1/auth/register", "", obj{"display_name": "Ahmet", "email": email, "password": testPassword}).session(201)
}

// registerVerified returns a session of an account whose e-mail is verified.
func (e *env) registerVerified(email string) session {
	e.t.Helper()
	s := e.register(email)
	e.do("POST", "/api/v1/auth/verify-email", s.access, obj{"code": e.mailedCode(email)}).want(200)
	return s
}

func (e *env) login(email, password string) response {
	e.t.Helper()
	return e.do("POST", "/api/v1/auth/login", "", obj{"email": email, "password": password})
}

func (e *env) refresh(refreshToken string) response {
	e.t.Helper()
	return e.do("POST", "/api/v1/auth/refresh", "", obj{"refresh_token": refreshToken})
}

func (e *env) exec(sql string, args ...any) {
	e.t.Helper()
	if _, err := e.pool.Exec(context.Background(), sql, args...); err != nil {
		e.t.Fatalf("%s: %v", sql, err)
	}
}

func (e *env) count(sql string, args ...any) int {
	e.t.Helper()
	var n int
	if err := e.pool.QueryRow(context.Background(), sql, args...).Scan(&n); err != nil {
		e.t.Fatalf("%s: %v", sql, err)
	}
	return n
}

// routeRule is what a route must demand from its caller.
type routeRule struct {
	access handler.Access
	// permission is the server permission of the route in docs/11-api-sozlesmesi.md.
	// A route that names a resource must have one, unless it is own.
	permission authz.Permission
	// own is set for a route that names something of the caller. It has its own test that
	// others get 404.
	own bool
	// hidden is set when a member without the permission gets 404 instead of 403.
	hidden bool
	// query is a valid query string for a route that needs one.
	query string
	// body is a valid request body, so that only the permission can reject the call.
	body any
	// prepare creates the body when it needs data in the database.
	prepare func(e *env) any
}

// expectedAccess lists every /api/v1 route. A new route must be added here on purpose.
var expectedAccess = map[string]routeRule{
	"POST /api/v1/auth/register":            {access: handler.AccessPublic},
	"POST /api/v1/auth/login":               {access: handler.AccessPublic},
	"POST /api/v1/auth/refresh":             {access: handler.AccessPublic},
	"POST /api/v1/auth/logout":              {access: handler.AccessPublic},
	"POST /api/v1/auth/forgot-password":     {access: handler.AccessPublic},
	"POST /api/v1/auth/reset-password":      {access: handler.AccessPublic},
	"POST /api/v1/auth/verify-email":        {access: handler.AccessSignedIn},
	"POST /api/v1/auth/resend-verification": {access: handler.AccessSignedIn},
	"GET /api/v1/me":                        {access: handler.AccessSignedIn},
	"PATCH /api/v1/me":                      {access: handler.AccessVerified},
	"PATCH /api/v1/me/email":                {access: handler.AccessSignedIn},
	"POST /api/v1/me/password":              {access: handler.AccessVerified},
	"POST /api/v1/me/delete":                {access: handler.AccessSignedIn},

	"GET /api/v1/servers":         {access: handler.AccessVerified},
	"POST /api/v1/servers":        {access: handler.AccessVerified},
	"GET /api/v1/servers/{id}":    {access: handler.AccessVerified, permission: authz.ServerView},
	"PATCH /api/v1/servers/{id}":  {access: handler.AccessVerified, permission: authz.ServerManage, body: obj{"name": "Yeni"}},
	"DELETE /api/v1/servers/{id}": {access: handler.AccessVerified, permission: authz.ServerManage},

	"POST /api/v1/servers/{id}/pair": {access: handler.AccessVerified, permission: authz.ServerManage,
		prepare: func(e *env) any { return obj{"code": e.startPairing().code} }},
	"POST /api/v1/servers/{id}/agent/revoke": {access: handler.AccessVerified, permission: authz.ServerManage},

	"GET /api/v1/servers/{id}/members":                       {access: handler.AccessVerified, permission: authz.MemberManage},
	"PATCH /api/v1/servers/{id}/members/{user_id}":           {access: handler.AccessVerified, permission: authz.MemberManage, body: obj{"role": "viewer"}},
	"DELETE /api/v1/servers/{id}/members/{user_id}":          {access: handler.AccessVerified, permission: authz.MemberManage},
	"GET /api/v1/servers/{id}/members/{user_id}/permissions": {access: handler.AccessVerified, permission: authz.MemberManage},
	"PUT /api/v1/servers/{id}/members/{user_id}/permissions": {access: handler.AccessVerified, permission: authz.MemberManage,
		body: obj{"role": "viewer", "grants": list()}},
	"GET /api/v1/servers/{id}/members/{user_id}/service-permissions": {access: handler.AccessVerified, permission: authz.MemberManage},
	"PUT /api/v1/servers/{id}/members/{user_id}/service-permissions": {access: handler.AccessVerified, permission: authz.MemberManage,
		body: obj{"items": list()}},

	"GET /api/v1/servers/{id}/invites":                {access: handler.AccessVerified, permission: authz.MemberManage},
	"POST /api/v1/servers/{id}/invites":               {access: handler.AccessVerified, permission: authz.MemberManage, body: obj{"role": "viewer"}},
	"DELETE /api/v1/servers/{id}/invites/{invite_id}": {access: handler.AccessVerified, permission: authz.MemberManage},
	"POST /api/v1/invites/preview":                    {access: handler.AccessVerified},
	"POST /api/v1/invites/accept":                     {access: handler.AccessVerified},

	"GET /api/v1/servers/{id}/services": {access: handler.AccessVerified, permission: authz.ServiceView},
	"GET /api/v1/services/{service_id}": {access: handler.AccessVerified, permission: authz.ServiceView},
	"POST /api/v1/services/{service_id}/commands": {access: handler.AccessVerified, permission: authz.ServiceStart,
		prepare: func(*env) any { return obj{"action": "start", "idempotency_key": uuid.NewString()} }},
	"POST /api/v1/services/{service_id}/logs": {access: handler.AccessVerified, permission: authz.LogsRead,
		prepare: func(*env) any { return obj{"idempotency_key": uuid.NewString()} }},
	// The command of the test belongs to somebody else.
	"GET /api/v1/commands/{command_id}": {access: handler.AccessVerified, permission: authz.CommandHistory, hidden: true},
	"GET /api/v1/servers/{id}/commands": {access: handler.AccessVerified, permission: authz.ServerView},

	"GET /api/v1/servers/{id}/metrics": {access: handler.AccessVerified, permission: authz.ServerView, query: "range=1h"},

	"GET /api/v1/servers/{id}/alert-rules": {access: handler.AccessVerified, permission: authz.AlertManage},
	"POST /api/v1/servers/{id}/alert-rules": {access: handler.AccessVerified, permission: authz.AlertManage,
		body: obj{"metric": "service_down", "duration_s": 10, "severity": "warning"}},
	"PATCH /api/v1/alert-rules/{rule_id}":     {access: handler.AccessVerified, permission: authz.AlertManage, body: obj{"enabled": false}},
	"DELETE /api/v1/alert-rules/{rule_id}":    {access: handler.AccessVerified, permission: authz.AlertManage},
	"GET /api/v1/alerts":                      {access: handler.AccessVerified},
	"GET /api/v1/alerts/{alert_id}":           {access: handler.AccessVerified, permission: authz.ServerView},
	"POST /api/v1/alerts/{alert_id}/ack":      {access: handler.AccessVerified, permission: authz.AlertAck},
	"POST /api/v1/alerts/{alert_id}/resolve":  {access: handler.AccessVerified, permission: authz.AlertAck},
	"GET /api/v1/notifications":               {access: handler.AccessVerified},
	"POST /api/v1/notifications/read-all":     {access: handler.AccessVerified},
	"GET /api/v1/me/notification-preferences": {access: handler.AccessVerified},
	"PUT /api/v1/me/notification-preferences": {access: handler.AccessVerified},
	// TestNotifications
	"POST /api/v1/notifications/{notification_id}/read": {access: handler.AccessVerified, own: true},
	"PUT /api/v1/me/notification-preferences/servers/{server_id}": {access: handler.AccessVerified, permission: authz.ServerView,
		body: preference()},
	"DELETE /api/v1/me/notification-preferences/servers/{server_id}": {access: handler.AccessVerified, permission: authz.ServerView},
	"POST /api/v1/devices": {access: handler.AccessVerified},

	"POST /api/v1/servers/{id}/terminal": {access: handler.AccessVerified, permission: authz.TerminalOpen, body: obj{"password": testPassword}},
	// TestTerminalStream
	"GET /api/v1/terminal/{session_id}/stream": {access: handler.AccessVerified, own: true},

	"GET /api/v1/servers/{id}/audit-logs": {access: handler.AccessVerified, permission: authz.AuditRead},
	"GET /api/v1/servers/{id}/reports":    {access: handler.AccessVerified, permission: authz.ReportView, query: "days=7"},
}

// expectedAgentAccess lists every /agent/v1 route.
var expectedAgentAccess = map[string]routeRule{
	"POST /agent/v1/pair/start": {access: handler.AccessPublic},
	"GET /agent/v1/pair/status": {access: handler.AccessPairing},
	"POST /agent/v1/heartbeat":  {access: handler.AccessAgent},
	"POST /agent/v1/metrics":    {access: handler.AccessAgent},

	"PUT /agent/v1/services":                      {access: handler.AccessAgent},
	"GET /agent/v1/commands/poll":                 {access: handler.AccessAgent},
	"POST /agent/v1/commands/{command_id}/ack":    {access: handler.AccessAgent},
	"POST /agent/v1/commands/{command_id}/result": {access: handler.AccessAgent},

	"POST /agent/v1/terminal/enable":             {access: handler.AccessAgent},
	"POST /agent/v1/terminal/disable":            {access: handler.AccessAgent},
	"GET /agent/v1/terminal/poll":                {access: handler.AccessTerminal},
	"GET /agent/v1/terminal/{session_id}/stream": {access: handler.AccessTerminal, own: true},
}

// scanRoutes returns every difference between routes and expected.
func scanRoutes(routes []handler.Route, expected map[string]routeRule) []string {
	var problems []string
	registered := map[string]bool{}
	for _, rt := range routes {
		key := rt.Method + " " + rt.Path
		registered[key] = true
		want, ok := expected[key]
		switch {
		case !ok:
			problems = append(problems, key+" is not in the expected list")
		case rt.Access != want.access:
			problems = append(problems, fmt.Sprintf("%s access = %v, want %v", key, rt.Access, want.access))
		case want.permission == "" && !want.own && strings.Contains(rt.Path, "{") && rt.Access != handler.AccessAgent:
			problems = append(problems, key+" has no expected permission")
		}
	}
	for key := range expected {
		if !registered[key] {
			problems = append(problems, key+" is not registered")
		}
	}
	return problems
}

func TestRouteScanCatchesDrift(t *testing.T) {
	t.Parallel()
	api := handler.NewAPI(handler.Config{Clock: clock.System{}})
	routes := api.Routes()
	if problems := scanRoutes(routes, expectedAccess); len(problems) != 0 {
		t.Fatalf("route table and expectedAccess differ: %v", problems)
	}
	if problems := scanRoutes(api.AgentRoutes(), expectedAgentAccess); len(problems) != 0 {
		t.Fatalf("agent route table and expectedAgentAccess differ: %v", problems)
	}

	unlisted := append(slices.Clone(routes), handler.Route{Method: "GET", Path: "/api/v1/unlisted"})
	loosened := slices.Clone(routes)
	loosened[len(loosened)-1].Access = handler.AccessPublic
	for name, broken := range map[string][]handler.Route{"unlisted": unlisted, "loosened": loosened, "missing": routes[1:]} {
		if problems := scanRoutes(broken, expectedAccess); len(problems) != 1 {
			t.Errorf("%s route: problems = %v, want exactly one", name, problems)
		}
	}
}

func TestRouteAccess(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	unverified := e.register("new@serverhelm.test")
	disabled := e.registerVerifiedAs("off@serverhelm.test")
	owner := e.registerVerifiedAs("owner@serverhelm.test")
	agentKey := e.pairedAgent(owner, e.createServer(owner, "Ev"))
	e.exec(`UPDATE users SET status = 'disabled' WHERE id = $1`, disabled.userID)

	for _, rt := range e.api.Routes() {
		if rt.Access == handler.AccessPublic {
			continue
		}
		path := unknownPath(rt)
		e.do(rt.Method, path, "", obj{}).wantError(401, "unauthorized")
		e.do(rt.Method, path, agentKey, obj{}).wantError(401, "unauthorized")
		e.do(rt.Method, path, disabled.access, obj{}).wantError(401, "account_disabled")
		if rt.Access == handler.AccessVerified {
			e.do(rt.Method, path, unverified.access, obj{}).wantError(403, "email_not_verified")
		}
	}

	e.clk.Advance(15 * time.Minute)
	e.do("GET", "/api/v1/me", unverified.access, nil).wantError(401, "token_expired")
}

// TestRoutePermissions calls every route that needs a server permission as each role.
// internal/authz proves the matrix itself; this proves that a route asks for the
// permission in expectedAccess.
func TestRoutePermissions(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	outsider := e.registerVerified("outsider@serverhelm.test")
	users := map[string]session{}
	for _, role := range []string{"owner", "admin", "operator", "viewer"} {
		users[role] = e.registerVerified(role + "@serverhelm.test")
	}

	for _, rt := range e.api.Routes() {
		key := rt.Method + " " + rt.Path
		rule := expectedAccess[key]
		if rule.permission == "" {
			continue
		}
		server := e.createServer(users["owner"], "Ev Sunucusu")
		if rule.permission == authz.TerminalOpen {
			e.terminalReady(server)
		}
		path := e.routePath(rt, server)
		body := rule.body
		if rule.prepare != nil {
			body = rule.prepare(e)
		}
		unknown := strings.Replace(path, server, uuid.NewString(), 1)
		if unknown == path { // the path names no server
			unknown = unknownPath(rt)
		}
		missing := e.do(rt.Method, unknown, users["owner"].access, body).wantError(404, "not_found")
		hidden := e.do(rt.Method, path, outsider.access, body).wantError(404, "not_found")
		if !reflect.DeepEqual(missing, hidden) {
			t.Errorf("%s tells a hidden server from a missing one: %v / %v", key, hidden, missing)
		}
		if strings.Count(rt.Path, "{") > 1 {
			// Even with every permission, one server does not lead to a resource of another.
			other := e.createServer(users["owner"], "Diğer")
			foreign := strings.Replace(e.routePath(rt, other), other, server, 1)
			e.do(rt.Method, foreign, users["owner"].access, body).wantError(404, "not_found")
		}

		// The owner comes last, because the call may delete the server.
		for _, role := range []string{"viewer", "operator", "admin", "owner"} {
			if role != "owner" {
				e.addMember(server, users[role], role)
			}
			allowed := e.count(`
				SELECT count(*) FROM role_permissions rp
				JOIN roles r ON r.id = rp.role_id
				JOIN permissions p ON p.id = rp.permission_id
				WHERE r.name = $1 AND p.code = $2`, role, string(rule.permission)) == 1
			r := e.do(rt.Method, e.routePath(rt, server), users[role].access, body)
			switch {
			case !allowed && rule.hidden:
				r.wantError(404, "not_found")
			case !allowed:
				r.wantError(403, "forbidden")
			case r.status >= 300:
				t.Errorf("%s as %s = %d %s", key, role, r.status, r.body)
			}
		}
	}
}

var pathParameter = regexp.MustCompile(`\{\w+\}`)

// unknownPath fills a route pattern with an id that nothing has.
func unknownPath(rt handler.Route) string {
	return pathParameter.ReplaceAllString(rt.Path, uuid.NewString())
}

// routePath fills a route pattern with a server and new resources on it, and adds the
// query. Every call needs its own path, because a request may delete what the path names.
func (e *env) routePath(rt handler.Route, serverID string) string {
	e.t.Helper()
	path := pathParameter.ReplaceAllStringFunc(rt.Path, func(name string) string {
		switch name {
		case "{id}", "{server_id}":
			return serverID
		case "{rule_id}":
			return e.storedRule(serverID, "agent_offline", 90)
		case "{alert_id}":
			return e.alert(serverID, "open")
		case "{user_id}":
			return e.newMember(serverID, "operator")
		case "{invite_id}":
			return e.storedInvite(serverID)
		case "{service_id}":
			return e.service(serverID, uuid.NewString(), "stopped")
		case "{command_id}":
			by := session{userID: e.newMember(serverID, "operator")}
			return e.storedCommand(by, serverID, e.service(serverID, uuid.NewString(), "stopped"), "start", "queued")
		default:
			e.t.Fatalf("%s: no test value for %s", rt.Path, name)
			return ""
		}
	})
	if query := expectedAccess[rt.Method+" "+rt.Path].query; query != "" {
		path += "?" + query
	}
	return path
}

// createServer adds a server through the API and returns its id.
func (e *env) createServer(owner session, name string) string {
	e.t.Helper()
	id, _ := e.do("POST", "/api/v1/servers", owner.access, obj{"name": name}).want(201).json()["id"].(string)
	return id
}

func (e *env) addMember(serverID string, user session, role string) {
	e.t.Helper()
	e.exec(`INSERT INTO server_members (server_id, user_id, role_id) SELECT $1, $2, id FROM roles WHERE name = $3`, serverID, user.userID, role)
	e.exec(`INSERT INTO member_permissions (server_member_id, permission_id)
		SELECT m.id, rp.permission_id FROM server_members m JOIN roles r ON r.id = m.role_id
		JOIN role_permissions rp ON rp.role_id = m.role_id JOIN permissions p ON p.id = rp.permission_id
		WHERE m.server_id = $1 AND m.user_id = $2 AND r.name <> 'owner' AND p.code NOT IN ('server.view', 'service.view')`, serverID, user.userID)
}

// noServices takes the permissions for all services from a member and keeps the others.
func (e *env) noServices(serverID, userID string) {
	e.t.Helper()
	e.exec(`DELETE FROM member_permissions mp USING server_members m, permissions p
		WHERE m.id = mp.server_member_id AND p.id = mp.permission_id AND m.server_id = $1 AND m.user_id = $2
		AND p.code IN ('service.start', 'service.stop', 'service.restart', 'logs.read')`, serverID, userID)
}

// newMember adds a member whose user never signs in, and returns the user's id.
func (e *env) newMember(serverID, role string) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO users (id, email, password_hash, display_name) VALUES ($1, $2, 'h', 'Zeynep')`, id, id+"@serverhelm.test")
	e.addMember(serverID, session{userID: id}, role)
	return id
}

// registerVerifiedAs is registerVerified with other pending mail discarded first.
func (e *env) registerVerifiedAs(email string) session {
	e.t.Helper()
	e.runBackground()
	return e.registerVerified(email)
}

func TestAccessLogKeepsRouteAndHidesSecrets(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.registerVerified("log@serverhelm.test")
	e.do("GET", "/api/v1/me", s.access, nil).want(200)
	logs := e.logs.String()
	if !strings.Contains(logs, `"route":"GET /api/v1/me"`) || strings.Contains(logs, "unmatched") {
		t.Errorf("authenticated routes must log their pattern: %s", logs)
	}
	for _, secret := range []string{testPassword, s.access, s.refresh, "log@serverhelm.test"} {
		if strings.Contains(logs, secret) {
			t.Errorf("log contains %q", secret)
		}
	}
}

func TestUserRequestLimit(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	s := e.register("busy@serverhelm.test")
	for range 300 {
		e.do("GET", "/api/v1/me", s.access, nil).want(200)
	}
	r := e.do("GET", "/api/v1/me", s.access, nil)
	r.wantError(429, "rate_limited")
	if r.header.Get("Retry-After") != "60" {
		t.Errorf("Retry-After = %q", r.header.Get("Retry-After"))
	}
}
