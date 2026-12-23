package httpx

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

func TestRateLimiterWithFakeClock(t *testing.T) {
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	lim := NewRateLimiter(clk, 2, time.Minute)

	// First two requests allowed for key A.
	if ok, _ := lim.Allow("a"); !ok {
		t.Fatal("1st request for a should be allowed")
	}
	clk.Advance(10 * time.Second)
	if ok, _ := lim.Allow("a"); !ok {
		t.Fatal("2nd request for a should be allowed")
	}

	// 3rd request blocked with Retry-After = 50s.
	ok, retryAfter := lim.Allow("a")
	if ok {
		t.Fatal("3rd request for a should be blocked")
	}
	if retryAfter != 50*time.Second {
		t.Fatalf("retryAfter = %v, want 50s", retryAfter)
	}

	// Different key is independent.
	if ok, _ := lim.Allow("b"); !ok {
		t.Fatal("request for b should be allowed")
	}

	// After 50s, first hit expires and a is allowed again.
	clk.Advance(50 * time.Second)
	if ok, _ := lim.Allow("a"); !ok {
		t.Fatal("request for a after window expiry should be allowed")
	}
}

func TestRateLimitMiddleware(t *testing.T) {
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	lim := NewRateLimiter(clk, 1, 30*time.Second)

	h := RequestID(RateLimit(lim, func(r *http.Request) string {
		return ClientIP(r, true)
	})(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	})))

	req1 := httptest.NewRequest(http.MethodPost, "/login", nil)
	req1.Header.Set("CF-Connecting-IP", "198.51.100.10")
	rec1 := httptest.NewRecorder()
	h.ServeHTTP(rec1, req1)
	if rec1.Code != http.StatusOK {
		t.Fatalf("first status = %d, want 200", rec1.Code)
	}

	clk.Advance(5 * time.Second)
	req2 := httptest.NewRequest(http.MethodPost, "/login", nil)
	req2.Header.Set("CF-Connecting-IP", "198.51.100.10")
	rec2 := httptest.NewRecorder()
	h.ServeHTTP(rec2, req2)
	if rec2.Code != http.StatusTooManyRequests {
		t.Fatalf("second status = %d, want 429", rec2.Code)
	}
	if got := rec2.Header().Get("Retry-After"); got != "25" {
		t.Fatalf("Retry-After = %q, want 25", got)
	}
}

func TestClientIP(t *testing.T) {
	req := httptest.NewRequest(http.MethodGet, "/", nil)
	req.RemoteAddr = "10.0.0.5:43210"
	req.Header.Set("CF-Connecting-IP", "203.0.113.42")

	if got := ClientIP(req, false); got != "10.0.0.5" {
		t.Errorf("trust=false got %q, want 10.0.0.5", got)
	}
	if got := ClientIP(req, true); got != "203.0.113.42" {
		t.Errorf("trust=true got %q, want 203.0.113.42", got)
	}

	// Invalid CF header falls back to RemoteAddr.
	req.Header.Set("CF-Connecting-IP", "spoofed-value")
	if got := ClientIP(req, true); got != "10.0.0.5" {
		t.Errorf("invalid CF header got %q, want 10.0.0.5", got)
	}
}

func TestRateLimiterRefund(t *testing.T) {
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	rl := NewRateLimiter(clk, 2, time.Minute)
	rl.Refund("a") // nothing recorded yet
	for i := range 5 {
		if ok, _ := rl.Allow("a"); !ok {
			t.Fatalf("refunded attempt %d still counted", i)
		}
		rl.Refund("a")
	}
	rl.Allow("a")
	rl.Allow("a")
	if ok, _ := rl.Allow("a"); ok {
		t.Error("limit not enforced after refunds")
	}
}
