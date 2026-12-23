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
	"regexp"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/mail"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/testdb"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

const (
	testPassword = "correct horse battery"
	testBaseURL  = "https://serverhelm.test"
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
	t      *testing.T
	pool   *pgxpool.Pool
	clk    *clock.Fake
	outbox *outbox
	queue  *manualQueue
	api    *handler.API
	server http.Handler
	logs   *bytes.Buffer
	nextIP int
}

func newEnv(t *testing.T) *env {
	t.Helper()
	e := &env{
		t:      t,
		pool:   testdb.Open(t),
		clk:    clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC)),
		outbox: &outbox{},
		queue:  &manualQueue{},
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
	accounts, err := service.NewAccounts(service.AccountsConfig{
		Store:           repository.NewStore(e.pool),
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
	e.api = handler.NewAPI(accounts, e.clk, false)
	mux := http.NewServeMux()
	e.api.Register(mux)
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
	var rd io.Reader
	if body != nil {
		raw, err := json.Marshal(body)
		if err != nil {
			e.t.Fatal(err)
		}
		rd = bytes.NewReader(raw)
	}
	req := httptest.NewRequest(method, path, rd)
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

// expectedAccess lists every /api/v1 route. A new route must be added here on purpose.
var expectedAccess = map[string]handler.Access{
	"POST /api/v1/auth/register":            handler.AccessPublic,
	"POST /api/v1/auth/login":               handler.AccessPublic,
	"POST /api/v1/auth/refresh":             handler.AccessPublic,
	"POST /api/v1/auth/logout":              handler.AccessPublic,
	"POST /api/v1/auth/forgot-password":     handler.AccessPublic,
	"POST /api/v1/auth/reset-password":      handler.AccessPublic,
	"POST /api/v1/auth/verify-email":        handler.AccessSignedIn,
	"POST /api/v1/auth/resend-verification": handler.AccessSignedIn,
	"GET /api/v1/me":                        handler.AccessSignedIn,
	"PATCH /api/v1/me":                      handler.AccessVerified,
	"PATCH /api/v1/me/email":                handler.AccessSignedIn,
	"POST /api/v1/me/password":              handler.AccessVerified,
}

func TestRouteAccess(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	unverified := e.register("new@serverhelm.test")
	disabled := e.registerVerifiedAs("off@serverhelm.test")
	e.exec(`UPDATE users SET status = 'disabled' WHERE id = $1`, disabled.userID)

	seen := 0
	for _, rt := range e.api.Routes() {
		key := rt.Method + " " + rt.Path
		want, ok := expectedAccess[key]
		if !ok {
			t.Errorf("%s is not in expectedAccess", key)
			continue
		}
		seen++
		if rt.Access != want {
			t.Errorf("%s access = %v, want %v", key, rt.Access, want)
		}
		if want == handler.AccessPublic {
			continue
		}
		e.do(rt.Method, rt.Path, "", obj{}).wantError(401, "unauthorized")
		e.do(rt.Method, rt.Path, "shagt_agentkey", obj{}).wantError(401, "unauthorized")
		e.do(rt.Method, rt.Path, disabled.access, obj{}).wantError(401, "account_disabled")
		if want == handler.AccessVerified {
			e.do(rt.Method, rt.Path, unverified.access, obj{}).wantError(403, "email_not_verified")
		}
	}
	if seen != len(expectedAccess) {
		t.Errorf("%d of %d expected routes are registered", seen, len(expectedAccess))
	}

	e.clk.Advance(15 * time.Minute)
	e.do("GET", "/api/v1/me", unverified.access, nil).wantError(401, "token_expired")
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
