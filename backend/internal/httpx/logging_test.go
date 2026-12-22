package httpx

import (
	"bytes"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

func TestAccessLogUsesRoutePatternAndOmitsSecrets(t *testing.T) {
	var logBuf bytes.Buffer
	logger := slog.New(slog.NewJSONHandler(&logBuf, nil))
	clk := clock.NewFake(time.Date(2026, 1, 31, 14, 0, 0, 0, time.UTC))

	mux := http.NewServeMux()
	mux.HandleFunc("GET /sifirla/{token}", func(w http.ResponseWriter, _ *http.Request) {
		clk.Advance(25 * time.Millisecond)
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	})
	mux.HandleFunc("GET /davet/{kod}", func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	})

	h := RequestID(AccessLog(logger, clk, false)(Recover(logger)(mux)))

	const secretToken = "SUPER_SECRET_RESET_TOKEN_12345"
	const secretInvite = "ABCD-EFGH-IJKL"
	const secretBearer = "Bearer SUPER_SECRET_JWT_TOKEN_999"
	const secretPassword = "MyVerySecretPassword!"

	req := httptest.NewRequest(http.MethodGet, "/sifirla/"+secretToken+"?debug=1", strings.NewReader(`{"password":"`+secretPassword+`"}`))
	req.Header.Set("Authorization", secretBearer)
	req.RemoteAddr = "203.0.113.7:54321"
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)

	// Unmatched route.
	req2 := httptest.NewRequest(http.MethodGet, "/nope/"+secretInvite, nil)
	h.ServeHTTP(httptest.NewRecorder(), req2)

	logs := logBuf.String()
	for _, secret := range []string{secretToken, secretInvite, secretBearer, secretPassword, "debug=1"} {
		if strings.Contains(logs, secret) {
			t.Fatalf("access log leaked secret %q:\n%s", secret, logs)
		}
	}

	lines := strings.Split(strings.TrimSpace(logs), "\n")
	if len(lines) != 2 {
		t.Fatalf("expected 2 log lines, got %d:\n%s", len(lines), logs)
	}

	var first, second map[string]any
	if err := json.Unmarshal([]byte(lines[0]), &first); err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal([]byte(lines[1]), &second); err != nil {
		t.Fatal(err)
	}

	if first["route"] != "GET /sifirla/{token}" {
		t.Errorf("first route = %v, want GET /sifirla/{token}", first["route"])
	}
	if first["duration_ms"] != float64(25) {
		t.Errorf("duration_ms = %v, want 25", first["duration_ms"])
	}
	if first["ip"] != "203.0.113.7" {
		t.Errorf("ip = %v, want 203.0.113.7", first["ip"])
	}
	if second["route"] != "unmatched" {
		t.Errorf("second route = %v, want unmatched", second["route"])
	}
}

func TestRecoverCatchesPanic(t *testing.T) {
	var logBuf bytes.Buffer
	logger := slog.New(slog.NewJSONHandler(&logBuf, nil))

	mux := http.NewServeMux()
	mux.HandleFunc("GET /boom", func(http.ResponseWriter, *http.Request) {
		panic("kaboom")
	})

	h := RequestID(AccessLog(logger, clock.NewFake(time.Now().UTC()), false)(Recover(logger)(mux)))
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/boom", nil))

	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, want 500", rec.Code)
	}
	if !strings.Contains(rec.Body.String(), `"code":"internal"`) {
		t.Errorf("unexpected body: %s", rec.Body.String())
	}
	if !strings.Contains(logBuf.String(), `"http handler panicked"`) {
		t.Errorf("expected panic log, got %s", logBuf.String())
	}
}
