package httpx

import (
	"bytes"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

func TestDecodeJSON(t *testing.T) {
	type payload struct {
		Name string `json:"name"`
	}

	// Valid JSON with unknown field ignored.
	req := httptest.NewRequest(http.MethodPost, "/", strings.NewReader(`{"name":"Ev","extra":123}`))
	rec := httptest.NewRecorder()
	var p payload
	if err := DecodeJSON(rec, req, &p); err != nil {
		t.Fatalf("DecodeJSON valid: %v", err)
	}
	if p.Name != "Ev" {
		t.Errorf("Name = %q, want Ev", p.Name)
	}

	// Malformed JSON.
	req = httptest.NewRequest(http.MethodPost, "/", strings.NewReader(`{bad`))
	if err := DecodeJSON(httptest.NewRecorder(), req, &p); !errors.Is(err, apperr.ErrBadRequest) {
		t.Errorf("malformed err = %v, want bad_request", err)
	}

	// Trailing garbage.
	req = httptest.NewRequest(http.MethodPost, "/", strings.NewReader(`{"name":"a"}{"name":"b"}`))
	if err := DecodeJSON(httptest.NewRecorder(), req, &p); !errors.Is(err, apperr.ErrBadRequest) {
		t.Errorf("trailing err = %v, want bad_request", err)
	}

	// Oversized body (> 1 MiB).
	huge := append([]byte(`{"name":"`), bytes.Repeat([]byte("a"), int(MaxBodyBytes))...)
	huge = append(huge, []byte(`"}`)...)
	req = httptest.NewRequest(http.MethodPost, "/", bytes.NewReader(huge))
	if err := DecodeJSON(httptest.NewRecorder(), req, &p); !errors.Is(err, apperr.ErrBadRequest) {
		t.Errorf("oversized err = %v, want bad_request", err)
	}
}

func TestParseUUID(t *testing.T) {
	if _, err := ParseUUID("00000000-0000-0000-0000-000000000001"); err != nil {
		t.Fatalf("valid UUID failed: %v", err)
	}
	if _, err := ParseUUID("not-a-uuid"); !errors.Is(err, apperr.ErrBadRequest) {
		t.Fatalf("invalid UUID err = %v, want bad_request", err)
	}
}

func TestValidator(t *testing.T) {
	v := NewValidator()
	v.DisplayName("display_name", Trim("  Derya  "))
	v.Email("email", Trim("derya@serverhelm.test"))
	v.Password("password", "1234567890")
	v.ServerName("name", "Ev Sunucusu")
	v.Description("description", "Salondaki mini PC")
	v.MaxUses("max_uses", 50)
	v.ExpiresInDays("expires_in_days", 7)
	v.Threshold("threshold", 90, 1, 100)
	v.DurationS("duration_s", 300, 60, 3600)
	v.Lines("lines", 200)
	s, e := "23:00", "07:00"
	v.QuietHours(&s, &e)
	if err := v.Err(); err != nil {
		t.Fatalf("expected valid input, got %v", err)
	}

	bad := NewValidator()
	bad.DisplayName("display_name", "")
	bad.Email("email", "not-an-email")
	bad.Password("password", "short")
	bad.ServerName("name", strings.Repeat("x", 61))
	bad.Description("description", strings.Repeat("x", 201))
	bad.MaxUses("max_uses", 51)
	bad.ExpiresInDays("expires_in_days", 5)
	bad.Threshold("threshold", 101, 1, 100)
	bad.DurationS("duration_s", 30, 60, 3600)
	bad.Lines("lines", 501)
	bad.QuietHours(&s, nil)

	appErr := apperr.FromError(bad.Err())
	if appErr.Code != apperr.CodeValidationFailed || appErr.Status != http.StatusUnprocessableEntity {
		t.Fatalf("expected 422 validation_failed, got %+v", appErr)
	}
	wantFields := []string{
		"display_name", "email", "password", "name", "description",
		"max_uses", "expires_in_days", "threshold", "duration_s", "lines", "quiet_start",
	}
	for _, f := range wantFields {
		if appErr.Fields[f] == "" {
			t.Errorf("missing validation error for field %q", f)
		}
	}

	// Password > 128 chars.
	tooLong := NewValidator()
	tooLong.Password("password", strings.Repeat("p", 129))
	if msg := apperr.FromError(tooLong.Err()).Fields["password"]; msg != "Parola en çok 128 karakter olabilir." {
		t.Errorf("password >128 message = %q", msg)
	}

	// Identical quiet hours rejected, however they are written.
	short := "7:00"
	for _, pair := range [][2]*string{{&s, &s}, {&short, &e}} {
		same := NewValidator()
		same.QuietHours(pair[0], pair[1])
		if same.Err() == nil {
			t.Errorf("expected %q and %q as quiet hours to fail", *pair[0], *pair[1])
		}
	}
}

func TestOptional(t *testing.T) {
	text := func(s string) *string { return &s }
	for body, want := range map[string]Optional[string]{
		`{}`:            {},
		`{"name":null}`: {Set: true},
		`{"name":""}`:   {Set: true, Value: text("")},
		`{"name":"Ev"}`: {Set: true, Value: text("Ev")},
	} {
		var got struct {
			Name Optional[string] `json:"name"`
		}
		if err := json.Unmarshal([]byte(body), &got); err != nil || !reflect.DeepEqual(got.Name, want) {
			t.Errorf("%s = %+v, %v", body, got.Name, err)
		}
	}
}
