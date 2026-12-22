package apperr

import (
	"errors"
	"fmt"
	"net/http"
	"testing"
	"time"
)

func TestAllCodesRegistered(t *testing.T) {
	codes := AllCodes()
	if len(codes) != 33 {
		t.Fatalf("registered %d codes, want 33", len(codes))
	}
	for _, code := range codes {
		e := New(code)
		if e.Code != code {
			t.Errorf("code %q returned %q", code, e.Code)
		}
		if e.Status < 400 || e.Status > 599 {
			t.Errorf("code %q has invalid status %d", code, e.Status)
		}
		if e.Message == "" {
			t.Errorf("code %q has empty message", code)
		}
	}
}

func TestErrorsIsAndFromError(t *testing.T) {
	cause := errors.New("sql: no rows")
	wrapped := fmt.Errorf("load server: %w", Wrap(CodeNotFound, cause))

	if !errors.Is(wrapped, ErrNotFound) {
		t.Fatalf("expected wrapped error to match ErrNotFound")
	}
	if !errors.Is(wrapped, cause) {
		t.Fatalf("expected wrapped error to unwrap to cause")
	}

	got := FromError(wrapped)
	if got.Code != CodeNotFound || got.Status != http.StatusNotFound {
		t.Fatalf("FromError = (%q, %d), want (%q, 404)", got.Code, got.Status, CodeNotFound)
	}

	raw := errors.New("secret db password leaked")
	internal := FromError(raw)
	if internal.Code != CodeInternal || internal.Status != http.StatusInternalServerError {
		t.Fatalf("FromError(raw) = (%q, %d), want (internal, 500)", internal.Code, internal.Status)
	}
	if internal.Message == raw.Error() {
		t.Fatalf("internal message leaked raw error text")
	}

	rl := RateLimited(5 * time.Second)
	if rl.Status != http.StatusTooManyRequests || rl.RetryAfter != 5*time.Second {
		t.Fatalf("RateLimited = %+v", rl)
	}
}
