// Package apitest provides a fake backend for tests. It follows
// docs/11-api-sozlesmesi.md and writes the JSON by hand instead of using the
// types of package api, so that a mistake in those types is noticed.
package apitest

import (
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"
)

// ServerName is the name of the server that every pairing is approved for.
const ServerName = "Ev Sunucusu"

const eventTimeout = 20 * time.Second

// Request is an authenticated request that the backend received.
type Request struct {
	Token string
	Body  map[string]any
}

// Backend is a fake backend. It keeps its state while it is stopped.
type Backend struct {
	// Codes receives the code of every started pairing.
	Codes chan string
	// Heartbeats receives every accepted heartbeat.
	Heartbeats chan Request
	// Services receives every accepted service list.
	Services chan Request
	// Metrics receives every accepted request with samples.
	Metrics chan Request
	// Results receives every accepted command result.
	Results chan Result

	t    testing.TB
	addr string

	mu       sync.Mutex
	server   *httptest.Server
	down     chan struct{} // closed by Stop
	pairings []*pairing
	revoked  map[string]bool // every issued token; true once revoked
	requests int
	arrived  chan struct{} // closed by the next request
	reject   func(w http.ResponseWriter)
	now      func() time.Time
	commands commands
	faults   []fault
}

type pairing struct {
	code    string
	secret  string
	answers chan string
	token   string
}

// New starts a backend that is stopped when the test ends.
func New(t testing.TB) *Backend {
	t.Helper()
	b := &Backend{
		Codes:      make(chan string, 16),
		Heartbeats: make(chan Request, 1024),
		Services:   make(chan Request, 1024),
		Metrics:    make(chan Request, 1024),
		Results:    make(chan Result, 1024),
		t:          t,
		addr:       "127.0.0.1:0",
		revoked:    make(map[string]bool),
		arrived:    make(chan struct{}),
		now:        func() time.Time { return time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC) },
		commands:   newCommands(),
	}
	b.Start()
	t.Cleanup(b.Stop)
	return b
}

// URL returns the address for SERVERHELM_URL. It does not change when the
// backend is stopped and started.
func (b *Backend) URL() string {
	return "http://" + strings.Replace(b.addr, "127.0.0.1", "localhost", 1)
}

// Start accepts connections again after Stop.
func (b *Backend) Start() {
	b.t.Helper()
	var lc net.ListenConfig
	listener, err := lc.Listen(b.t.Context(), "tcp", b.addr)
	if err != nil {
		b.t.Fatalf("start fake backend: %v", err)
	}
	b.addr = listener.Addr().String()

	b.mu.Lock()
	b.down = make(chan struct{})
	b.mu.Unlock()

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		WriteJSON(w, http.StatusOK, `{"status":"ok"}`)
	})
	mux.HandleFunc("POST /agent/v1/pair/start", b.pairStart)
	mux.HandleFunc("GET /agent/v1/pair/status", b.pairStatus)
	mux.HandleFunc("POST /agent/v1/heartbeat", b.heartbeat)
	mux.HandleFunc("PUT /agent/v1/services", b.services)
	mux.HandleFunc("POST /agent/v1/metrics", b.metrics)
	mux.HandleFunc("GET /agent/v1/commands/poll", b.pollCommands)
	mux.HandleFunc("POST /agent/v1/commands/{id}/ack", b.ackCommand)
	mux.HandleFunc("POST /agent/v1/commands/{id}/result", b.commandResult)

	server := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b.mu.Lock()
		b.requests++
		close(b.arrived)
		b.arrived = make(chan struct{})
		fail := b.takeFault(r.URL.Path)
		b.mu.Unlock()
		if fail != nil {
			fail(w, r, mux)
			return
		}
		mux.ServeHTTP(w, r)
	}))
	_ = server.Listener.Close()
	server.Listener = listener
	server.Start()

	b.mu.Lock()
	b.server = server
	b.mu.Unlock()
}

// Stop closes the port and every connection. It may be called repeatedly.
func (b *Backend) Stop() {
	b.mu.Lock()
	server := b.server
	b.server = nil
	if server != nil {
		// Otherwise a poll that arrives right now would be held open and Close
		// would wait for it.
		close(b.down)
	}
	b.mu.Unlock()
	if server != nil {
		server.CloseClientConnections()
		server.Close()
	}
}

// SetClock sets the clock that server_time is read from. Without it the time
// stands still.
func (b *Backend) SetClock(now func() time.Time) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.now = now
}

// Requests returns the number of requests received so far.
func (b *Backend) Requests() int {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.requests
}

// WaitForRequests waits until n requests have been received. A request that the
// agent cancels right after sending it is otherwise counted at any later time.
func (b *Backend) WaitForRequests(n int) {
	b.t.Helper()
	for {
		b.mu.Lock()
		received, arrived := b.requests, b.arrived
		b.mu.Unlock()
		if received >= n {
			return
		}
		receive(b.t, arrived, "a request")
	}
}

// RejectPairing makes pair/start fail with 429 and the given error.
func (b *Backend) RejectPairing(code, message string) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.reject = func(w http.ResponseWriter) { WriteError(w, http.StatusTooManyRequests, code, message) }
}

// Answer lets one pair/status request for code return with the given status:
// "pending", "approved" or "expired". "lost" approves the pairing but breaks
// the connection before the response is complete.
func (b *Backend) Answer(code, status string) {
	b.t.Helper()
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, p := range b.pairings {
		if p.code == code {
			p.answers <- status
			return
		}
	}
	b.t.Errorf("no pairing with code %s", code)
}

// AddToken registers an agent token as if it came from an earlier pairing.
func (b *Backend) AddToken(token string) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.revoked[token] = false
}

// RevokeAll revokes every token issued so far.
func (b *Backend) RevokeAll() {
	b.mu.Lock()
	defer b.mu.Unlock()
	for token := range b.revoked {
		b.revoked[token] = true
	}
}

// Secrets returns every credential the backend has handed out.
func (b *Backend) Secrets() []string {
	b.mu.Lock()
	defer b.mu.Unlock()
	var secrets []string
	for token := range b.revoked {
		secrets = append(secrets, token)
	}
	for _, p := range b.pairings {
		secrets = append(secrets, p.secret)
	}
	return secrets
}

// NextCode waits for a pairing to start and returns its code.
func (b *Backend) NextCode() string {
	b.t.Helper()
	return receive(b.t, b.Codes, "a pairing")
}

// NextHeartbeat waits for the next accepted heartbeat.
func (b *Backend) NextHeartbeat() Request {
	b.t.Helper()
	return receive(b.t, b.Heartbeats, "a heartbeat")
}

// NextServices waits for the next accepted service list.
func (b *Backend) NextServices() []any {
	b.t.Helper()
	return receive(b.t, b.Services, "a service list").Body["services"].([]any)
}

// NextMetrics waits for the next accepted samples.
func (b *Backend) NextMetrics() []any {
	b.t.Helper()
	return receive(b.t, b.Metrics, "samples").Body["samples"].([]any)
}

func receive[T any](t testing.TB, c <-chan T, what string) T {
	t.Helper()
	select {
	case v := <-c:
		return v
	case <-time.After(eventTimeout):
		t.Fatalf("timed out waiting for %s", what)
		panic("unreachable")
	}
}

func (b *Backend) pairStart(w http.ResponseWriter, r *http.Request) {
	var body map[string]any
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil || body["version"] == nil || body["os_info"] == nil {
		WriteError(w, http.StatusUnprocessableEntity, "validation_failed", "Bazı alanlar geçersiz.")
		return
	}
	b.mu.Lock()
	if reject := b.reject; reject != nil {
		b.mu.Unlock()
		reject(w)
		return
	}
	n := len(b.pairings) + 1
	p := &pairing{
		code:    fmt.Sprintf("K7F2-9QX%d", n+1),
		secret:  fmt.Sprintf("test-pairing-%d", n),
		answers: make(chan string, 16),
	}
	b.pairings = append(b.pairings, p)
	b.mu.Unlock()

	WriteJSON(w, http.StatusCreated, fmt.Sprintf(
		`{"code":%q,"pairing_secret":%q,"expires_at":"2026-01-31T14:42:00Z"}`, p.code, p.secret))
	b.Codes <- p.code
}

func (b *Backend) pairStatus(w http.ResponseWriter, r *http.Request) {
	p := b.findPairing(bearer(r))
	if p == nil {
		WriteError(w, http.StatusUnauthorized, "unauthorized", "Oturum bulunamadı. Yeniden giriş yap.")
		return
	}
	select {
	case <-r.Context().Done():
	case status := <-p.answers:
		if status != "approved" && status != "lost" {
			WriteJSON(w, http.StatusOK, fmt.Sprintf(`{"status":%q}`, status))
			return
		}
		b.mu.Lock()
		p.token = fmt.Sprintf("shagt_test-%d", len(b.revoked)+1)
		b.revoked[p.token] = false
		b.mu.Unlock()
		if status == "lost" {
			// Without a partial body net/http would silently repeat the GET.
			WriteJSON(w, http.StatusOK, `{"status":`)
			_ = http.NewResponseController(w).Flush()
			panic(http.ErrAbortHandler)
		}
		WriteJSON(w, http.StatusOK, fmt.Sprintf(
			`{"status":"approved","agent_token":%q,"server_name":%q}`, p.token, ServerName))
	}
}

// findPairing returns nil for an unknown secret and for a pairing whose token
// was already delivered.
func (b *Backend) findPairing(secret string) *pairing {
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, p := range b.pairings {
		if p.secret == secret && p.token == "" {
			return p
		}
	}
	return nil
}

func (b *Backend) heartbeat(w http.ResponseWriter, r *http.Request) {
	token, ok := b.Authenticate(w, r)
	if !ok {
		return
	}
	var body map[string]any
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		WriteError(w, http.StatusBadRequest, "bad_request", "İstek anlaşılamadı.")
		return
	}
	b.mu.Lock()
	now := b.now()
	b.mu.Unlock()
	WriteJSON(w, http.StatusOK, fmt.Sprintf(`{"server_time":%q}`, now.UTC().Format(time.RFC3339Nano)))
	b.Heartbeats <- Request{Token: token, Body: body}
}

func (b *Backend) services(w http.ResponseWriter, r *http.Request) {
	token, ok := b.Authenticate(w, r)
	if !ok {
		return
	}
	var body map[string]any
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		WriteError(w, http.StatusBadRequest, "bad_request", "İstek anlaşılamadı.")
		return
	}
	if _, ok := body["services"].([]any); !ok {
		WriteError(w, http.StatusUnprocessableEntity, "validation_failed", "Bazı alanlar geçersiz.")
		return
	}
	// Before the response, so that a test finds the list as soon as the agent
	// is idle again.
	b.Services <- Request{Token: token, Body: body}
	w.WriteHeader(http.StatusNoContent)
}

// maxSamples is the largest number of samples that docs/11 allows in a request.
const maxSamples = 120

func (b *Backend) metrics(w http.ResponseWriter, r *http.Request) {
	token, ok := b.Authenticate(w, r)
	if !ok {
		return
	}
	var body map[string]any
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		WriteError(w, http.StatusBadRequest, "bad_request", "İstek anlaşılamadı.")
		return
	}
	samples, ok := body["samples"].([]any)
	if !ok || len(samples) > maxSamples || slices.ContainsFunc(samples, func(v any) bool { return !isSample(v) }) {
		WriteError(w, http.StatusUnprocessableEntity, "validation_failed", "Bazı alanlar geçersiz.")
		return
	}
	b.Metrics <- Request{Token: token, Body: body}
	WriteJSON(w, http.StatusOK, fmt.Sprintf(`{"accepted":%d,"dropped":0}`, len(samples)))
}

// isSample reports whether every field of docs/11 is there. Only temp_c may be
// null, but it must not be left out.
func isSample(v any) bool {
	sample, ok := v.(map[string]any)
	if _, isTime := sample["ts"].(string); !ok || !isTime {
		return false
	}
	for _, field := range []string{"cpu_pct", "mem_pct", "disk_pct", "net_rx_bps", "net_tx_bps"} {
		if _, isNumber := sample[field].(float64); !isNumber {
			return false
		}
	}
	_, ok = sample["temp_c"]
	return ok
}

// Authenticate checks the agent token. If it is not valid it writes the
// documented 401 response and returns false.
func (b *Backend) Authenticate(w http.ResponseWriter, r *http.Request) (string, bool) {
	token := bearer(r)
	if !strings.HasPrefix(token, "shagt_") {
		WriteError(w, http.StatusUnauthorized, "unauthorized", "Oturum bulunamadı. Yeniden giriş yap.")
		return "", false
	}
	b.mu.Lock()
	revoked, known := b.revoked[token]
	b.mu.Unlock()
	if !known || revoked {
		WriteError(w, http.StatusUnauthorized, "agent_revoked", "Ajan anahtarı geçersiz. Sunucuyu yeniden eşleştir.")
		return "", false
	}
	return token, true
}

func bearer(r *http.Request) string {
	token, _ := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	return token
}

// WriteJSON writes a raw JSON response.
func WriteJSON(w http.ResponseWriter, status int, body string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_, _ = w.Write([]byte(body))
}

// WriteError writes the error envelope of docs/11.
func WriteError(w http.ResponseWriter, status int, code, message string) {
	WriteJSON(w, status, fmt.Sprintf(`{"error":{"code":%q,"message":%q},"request_id":"test-request"}`, code, message))
}
