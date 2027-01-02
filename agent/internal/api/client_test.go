package api_test

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
)

const testToken api.Secret = "shagt_client"

type recorded struct {
	method, path, authorization, userAgent string
	body                                   any
}

// serve answers every request with the given response and records it.
func serve(t *testing.T, status int, body string) (*api.Client, *recorded) {
	t.Helper()
	var got recorded
	client := newClient(t, func(w http.ResponseWriter, r *http.Request) {
		got = recorded{
			method: r.Method, path: r.URL.Path,
			authorization: r.Header.Get("Authorization"), userAgent: r.UserAgent(),
		}
		if raw, _ := io.ReadAll(r.Body); len(raw) > 0 {
			if err := json.Unmarshal(raw, &got.body); err != nil {
				t.Errorf("request body is not JSON: %v", err)
			}
		}
		apitest.WriteJSON(w, status, body)
	})
	return client, &got
}

func newClient(t *testing.T, handler http.HandlerFunc) *api.Client {
	t.Helper()
	server := httptest.NewServer(handler)
	t.Cleanup(server.Close)
	client, err := api.New(strings.Replace(server.URL, "127.0.0.1", "localhost", 1), "1.2.3")
	if err != nil {
		t.Fatal(err)
	}
	return client
}

// TestEndpoints checks every request and response against docs/11.
func TestEndpoints(t *testing.T) {
	ctx := context.Background()
	at := time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)
	temp, limit, text := 54.0, int64(2147483648), "tamam"

	tests := []struct {
		name         string
		status       int
		response     string
		call         func(c *api.Client) (any, error)
		method, path string
		token        string
		request      string
		want         any
	}{
		{
			name: "health", status: 200, response: `{"status":"ok"}`,
			call:   func(c *api.Client) (any, error) { return nil, c.Health(ctx) },
			method: "GET", path: "/healthz",
		},
		{
			name: "pair start", status: 201,
			response: `{"code":"K7F2-9QXM","pairing_secret":"test-pairing","expires_at":"2026-01-31T14:32:00Z"}`,
			call: func(c *api.Client) (any, error) {
				return c.PairStart(ctx, api.PairStartRequest{Version: "0.1.0", OSInfo: "Ubuntu 24.04"})
			},
			method: "POST", path: "/agent/v1/pair/start",
			request: `{"version":"0.1.0","os_info":"Ubuntu 24.04"}`,
			want:    api.PairStartResponse{Code: "K7F2-9QXM", PairingSecret: "test-pairing", ExpiresAt: at},
		},
		{
			name: "pair status pending", status: 200, response: `{"status":"pending"}`,
			call:   func(c *api.Client) (any, error) { return c.PairStatus(ctx, "test-pairing") },
			method: "GET", path: "/agent/v1/pair/status", token: "test-pairing",
			want: api.PairStatusResponse{Status: api.PairPending},
		},
		{
			name: "pair status approved", status: 200,
			response: `{"status":"approved","agent_token":"shagt_new","server_name":"Ev Sunucusu"}`,
			call:     func(c *api.Client) (any, error) { return c.PairStatus(ctx, "test-pairing") },
			method:   "GET", path: "/agent/v1/pair/status", token: "test-pairing",
			want: api.PairStatusResponse{Status: api.PairApproved, AgentToken: "shagt_new", ServerName: "Ev Sunucusu"},
		},
		{
			name: "heartbeat", status: 200, response: `{"server_time":"2026-01-31T14:32:00Z"}`,
			call: func(c *api.Client) (any, error) {
				return c.Agent(testToken).Heartbeat(ctx, api.HeartbeatRequest{
					Version: "0.1.0", OSInfo: "Ubuntu 24.04", BootedAt: &at,
					System: api.HostSystem{
						PingMS: new(int64(42)), Power: &api.HostPower{OnBattery: true, BatteryPct: 64, BatteryHealthPct: new(73.5)},
						MemUsedBytes: new(int64(1)), MemTotalBytes: new(int64(2)), DiskUsedBytes: new(int64(3)), DiskTotalBytes: new(int64(4)),
						RebootRequired: new(false),
					},
				})
			},
			method: "POST", path: "/agent/v1/heartbeat", token: string(testToken),
			request: `{"version":"0.1.0","os_info":"Ubuntu 24.04","booted_at":"2026-01-31T14:32:00Z","system":{"ping_ms":42,"power":{"on_battery":true,"battery_pct":64,"battery_health_pct":73.5},"mem_used_bytes":1,"mem_total_bytes":2,"disk_used_bytes":3,"disk_total_bytes":4,"reboot_required":false}}`,
			want:    api.HeartbeatResponse{ServerTime: at},
		},
		{
			name: "heartbeat with unknown boot time", status: 200, response: `{"server_time":"2026-01-31T14:32:00Z"}`,
			call: func(c *api.Client) (any, error) {
				return c.Agent(testToken).Heartbeat(ctx, api.HeartbeatRequest{Version: "0.1.0", OSInfo: "linux"})
			},
			method: "POST", path: "/agent/v1/heartbeat", token: string(testToken),
			request: `{"version":"0.1.0","os_info":"linux","booted_at":null,"system":{"ping_ms":null,"power":null,"mem_used_bytes":null,"mem_total_bytes":null,"disk_used_bytes":null,"disk_total_bytes":null,"reboot_required":null}}`,
			want:    api.HeartbeatResponse{ServerTime: at},
		},
		{
			name: "metrics", status: 200, response: `{"accepted":1,"dropped":1}`,
			call: func(c *api.Client) (any, error) {
				return c.Agent(testToken).SendMetrics(ctx, []api.Sample{
					{TS: at, CPUPct: 34.5, MemPct: 61, DiskPct: 72, TempC: &temp, NetRxBps: 10, NetTxBps: 20},
					{TS: at},
				})
			},
			method: "POST", path: "/agent/v1/metrics", token: string(testToken),
			request: `{"samples":[
				{"ts":"2026-01-31T14:32:00Z","cpu_pct":34.5,"mem_pct":61,"disk_pct":72,"temp_c":54,"net_rx_bps":10,"net_tx_bps":20},
				{"ts":"2026-01-31T14:32:00Z","cpu_pct":0,"mem_pct":0,"disk_pct":0,"temp_c":null,"net_rx_bps":0,"net_tx_bps":0}]}`,
			want: api.MetricsResponse{Accepted: 1, Dropped: 1},
		},
		{
			name: "metrics without samples", status: 200, response: `{"accepted":0,"dropped":0}`,
			call:   func(c *api.Client) (any, error) { return c.Agent(testToken).SendMetrics(ctx, nil) },
			method: "POST", path: "/agent/v1/metrics", token: string(testToken),
			request: `{"samples":[]}`,
			want:    api.MetricsResponse{},
		},
		{
			name: "services", status: 204,
			call: func(c *api.Client) (any, error) {
				return nil, c.Agent(testToken).PutServices(ctx, []api.AgentService{
					{ExternalRef: "minecraft", Name: "minecraft", Kind: api.KindGameServer, Image: "itzg/minecraft-server", MemLimitBytes: &limit, Status: api.ServiceRunning},
					{ExternalRef: "jellyfin", Name: "jellyfin", Kind: api.KindContainer, Image: "jellyfin/jellyfin", Status: api.ServiceStopped},
				})
			},
			method: "PUT", path: "/agent/v1/services", token: string(testToken),
			request: `{"services":[
				{"external_ref":"minecraft","name":"minecraft","kind":"game_server","image":"itzg/minecraft-server","mem_limit_bytes":2147483648,"status":"running"},
				{"external_ref":"jellyfin","name":"jellyfin","kind":"container","image":"jellyfin/jellyfin","mem_limit_bytes":null,"status":"stopped"}]}`,
		},
		{
			name: "no services", status: 204,
			call:   func(c *api.Client) (any, error) { return nil, c.Agent(testToken).PutServices(ctx, nil) },
			method: "PUT", path: "/agent/v1/services", token: string(testToken),
			request: `{"services":[]}`,
		},
		{
			name: "poll commands", status: 200,
			response: `{"commands":[
				{"id":"c1","action":"logs_tail","external_ref":"minecraft","args":{"lines":200},"expires_at":"2026-01-31T14:32:00Z"},
				{"id":"c2","action":"format_disk","external_ref":"minecraft","args":{},"expires_at":"2026-01-31T14:32:00Z","extra":1}]}`,
			call:   func(c *api.Client) (any, error) { return c.Agent(testToken).PollCommands(ctx) },
			method: "GET", path: "/agent/v1/commands/poll", token: string(testToken),
			want: []api.AgentCommand{
				{ID: "c1", Action: api.ActionLogsTail, ExternalRef: "minecraft", Args: api.CommandArgs{Lines: 200}, ExpiresAt: at},
				{ID: "c2", Action: "format_disk", ExternalRef: "minecraft", ExpiresAt: at},
			},
		},
		{
			name: "ack", status: 204,
			call:   func(c *api.Client) (any, error) { return nil, c.Agent(testToken).AckCommand(ctx, "c1") },
			method: "POST", path: "/agent/v1/commands/c1/ack", token: string(testToken),
		},
		{
			name: "result", status: 204,
			call: func(c *api.Client) (any, error) {
				return nil, c.Agent(testToken).SendResult(ctx, "c1", api.CommandResult{Outcome: api.OutcomeSucceeded})
			},
			method: "POST", path: "/agent/v1/commands/c1/result", token: string(testToken),
			request: `{"outcome":"succeeded"}`,
		},
		{
			name: "result with message and output", status: 204,
			call: func(c *api.Client) (any, error) {
				return nil, c.Agent(testToken).SendResult(ctx, "c1", api.CommandResult{Outcome: api.OutcomeFailed, Message: &text, Output: &text})
			},
			method: "POST", path: "/agent/v1/commands/c1/result", token: string(testToken),
			request: `{"outcome":"failed","message":"tamam","output":"tamam"}`,
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			client, got := serve(t, tt.status, tt.response)
			result, err := tt.call(client)
			if err != nil {
				t.Fatal(err)
			}
			if !reflect.DeepEqual(result, tt.want) {
				t.Errorf("result = %+v, want %+v", result, tt.want)
			}
			if got.method != tt.method || got.path != tt.path {
				t.Errorf("request = %s %s, want %s %s", got.method, got.path, tt.method, tt.path)
			}
			wantAuth := ""
			if tt.token != "" {
				wantAuth = "Bearer " + tt.token
			}
			if got.authorization != wantAuth {
				t.Errorf("Authorization = %q, want %q", got.authorization, wantAuth)
			}
			if got.userAgent != "serverhelm-agent/1.2.3" {
				t.Errorf("User-Agent = %q", got.userAgent)
			}
			var wantBody any
			if tt.request != "" {
				if err := json.Unmarshal([]byte(tt.request), &wantBody); err != nil {
					t.Fatal(err)
				}
			}
			if !reflect.DeepEqual(got.body, wantBody) {
				t.Errorf("body = %v, want %v", got.body, wantBody)
			}
		})
	}
}

func TestErrorResponse(t *testing.T) {
	client := newClient(t, func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Retry-After", "42")
		apitest.WriteError(w, http.StatusTooManyRequests, "rate_limited", "Çok fazla deneme yaptın.")
	})
	_, err := client.PairStart(context.Background(), api.PairStartRequest{})
	var apiErr *api.Error
	if !errors.As(err, &apiErr) {
		t.Fatalf("err = %v, want *api.Error", err)
	}
	want := api.Error{
		Status: 429, Code: api.CodeRateLimited, Message: "Çok fazla deneme yaptın.",
		RequestID: "test-request", RetryAfter: 42 * time.Second,
	}
	if *apiErr != want {
		t.Errorf("error = %+v, want %+v", *apiErr, want)
	}
}

func TestErrorClassification(t *testing.T) {
	const revokedBody = `{"error":{"code":"agent_revoked","message":"x"},"request_id":"r"}`
	tests := []struct {
		name               string
		status             int
		body               string
		revoked, temporary bool
	}{
		{"revoked", 401, revokedBody, true, false},
		{"other 401", 401, `{"error":{"code":"unauthorized","message":"x"},"request_id":"r"}`, false, false},
		{"401 page of a proxy", 401, "<html>agent_revoked</html>", false, false},
		{"403 page of a proxy", 403, "<html></html>", false, false},
		{"server error", 500, `{"error":{"code":"internal","message":"x"},"request_id":"r"}`, false, true},
		{"bad gateway", 502, "<html></html>", false, true},
		{"rate limited", 429, `{"error":{"code":"rate_limited","message":"x"},"request_id":"r"}`, false, true},
		{"200 that is not JSON", 200, "<html></html>", false, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			client, _ := serve(t, tt.status, tt.body)
			_, err := client.Agent(testToken).Heartbeat(context.Background(), api.HeartbeatRequest{})
			if err == nil {
				t.Fatal("expected an error")
			}
			if got := api.IsRevoked(err); got != tt.revoked {
				t.Errorf("IsRevoked = %v, want %v", got, tt.revoked)
			}
			if got := api.IsTemporary(err); got != tt.temporary {
				t.Errorf("IsTemporary = %v, want %v", got, tt.temporary)
			}
		})
	}
}

// Only the documented 204 allows a command to be executed.
func TestAckRequiresNoContent(t *testing.T) {
	client, _ := serve(t, http.StatusOK, `{}`)
	if err := client.Agent(testToken).AckCommand(context.Background(), "c1"); err == nil {
		t.Error("a 200 was accepted as an acknowledgement")
	}
}

func TestRedirectIsNotFollowed(t *testing.T) {
	requests := 0
	client := newClient(t, func(w http.ResponseWriter, r *http.Request) {
		requests++
		http.Redirect(w, r, "/elsewhere", http.StatusTemporaryRedirect)
	})
	if _, err := client.Agent(testToken).Heartbeat(context.Background(), api.HeartbeatRequest{}); err == nil {
		t.Error("a redirect was treated as success")
	}
	if requests != 1 {
		t.Errorf("%d requests, want 1", requests)
	}
}

func TestCanceledRequest(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	client := newClient(t, func(_ http.ResponseWriter, r *http.Request) {
		// The server notices a closed connection only after reading the body.
		_, _ = io.Copy(io.Discard, r.Body)
		cancel()
		<-r.Context().Done()
	})
	if _, err := client.Agent(testToken).PollCommands(ctx); !errors.Is(err, context.Canceled) {
		t.Errorf("err = %v, want context.Canceled", err)
	}
}

func TestErrorsNeverContainCredentials(t *testing.T) {
	const newToken = "shagt_undelivered"
	bodies := map[string]string{
		"echoed header": string(testToken),
		"broken JSON":   `{"status":"approved","agent_token":"` + newToken + `",`,
		"wrong type":    `{"status":"approved","agent_token":{"` + newToken + `":1}}`,
	}
	for name, body := range bodies {
		for _, status := range []int{200, 400, 500} {
			client, _ := serve(t, status, body)
			_, err := client.PairStatus(context.Background(), testToken)
			if err == nil {
				t.Fatalf("%s: expected an error", name)
			}
			assertNoSecret(t, err.Error(), string(testToken), newToken)
		}
	}

	stopped := httptest.NewServer(http.NotFoundHandler())
	stopped.Close()
	client, err := api.New(strings.Replace(stopped.URL, "127.0.0.1", "localhost", 1), "1.2.3")
	if err != nil {
		t.Fatal(err)
	}
	_, err = client.Agent(testToken).PollCommands(context.Background())
	if err == nil {
		t.Fatal("expected a connection error")
	}
	assertNoSecret(t, err.Error(), string(testToken))
	if !strings.HasPrefix(err.Error(), "GET /agent/v1/commands/poll: ") {
		t.Errorf("error does not name the route: %v", err)
	}
}

func assertNoSecret(t *testing.T, text string, secrets ...string) {
	t.Helper()
	for _, secret := range secrets {
		if strings.Contains(text, secret) {
			t.Errorf("credential found in %q", text)
		}
	}
}

func TestParseURL(t *testing.T) {
	valid := []string{
		"https://example.test", "https://example.test/", "https://example.test:8443", "https://192.0.2.1",
		"http://localhost", "http://localhost:8080", "HTTP://LOCALHOST:8080",
	}
	for _, raw := range valid {
		if _, err := api.ParseURL(raw); err != nil {
			t.Errorf("%s: %v", raw, err)
		}
	}
	invalid := []string{
		"", "example.test", "localhost:8080", "https://", "ftp://example.test", "://",
		"http://example.test", "http://192.0.2.1", "http://127.0.0.1:8080", "http://localhost.example.test",
		"http://localhost@example.test", "https://user:hunter2@example.test", "https://example.test?a=b",
	}
	for _, raw := range invalid {
		_, err := api.ParseURL(raw)
		if !errors.Is(err, api.ErrInvalidURL) {
			t.Errorf("%s: err = %v, want ErrInvalidURL", raw, err)
		}
		if _, err := api.New(raw, "1.2.3"); err == nil {
			t.Errorf("%s: New accepted the address", raw)
		}
		if err != nil && strings.Contains(err.Error(), "hunter2") {
			t.Errorf("error contains the password: %v", err)
		}
	}
}
