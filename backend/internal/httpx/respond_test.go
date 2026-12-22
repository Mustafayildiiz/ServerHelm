package httpx

import (
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

func TestWriteErrorAllCodes(t *testing.T) {
	for _, code := range apperr.AllCodes() {
		t.Run(string(code), func(t *testing.T) {
			err := error(apperr.New(code))
			if code == apperr.CodeValidationFailed {
				err = apperr.Validation(map[string]string{"password": "Parola en az 10 karakter olmalı."})
			}
			if code == apperr.CodeRateLimited {
				err = apperr.RateLimited(12500 * time.Millisecond)
			}

			rec := httptest.NewRecorder()
			req := httptest.NewRequest(http.MethodGet, "/test", nil)
			RequestID(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				WriteError(w, r, err)
			})).ServeHTTP(rec, req)

			wantStatus := apperr.New(code).Status
			if rec.Code != wantStatus {
				t.Fatalf("status = %d, want %d", rec.Code, wantStatus)
			}
			if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
				t.Errorf("Content-Type = %q", ct)
			}
			reqID := rec.Header().Get("X-Request-Id")
			if reqID == "" {
				t.Fatal("missing X-Request-Id header")
			}

			var env map[string]any
			if err := json.Unmarshal(rec.Body.Bytes(), &env); err != nil {
				t.Fatalf("unmarshal body: %v (%s)", err, rec.Body.String())
			}
			if env["request_id"] != reqID {
				t.Errorf("request_id = %v, want %q", env["request_id"], reqID)
			}
			errObj, ok := env["error"].(map[string]any)
			if !ok {
				t.Fatalf("missing error object: %#v", env)
			}
			if errObj["code"] != string(code) {
				t.Errorf("error.code = %v, want %q", errObj["code"], code)
			}
			if msg, _ := errObj["message"].(string); msg == "" {
				t.Errorf("error.message is empty")
			}

			if code == apperr.CodeValidationFailed {
				fields, ok := errObj["fields"].(map[string]any)
				if !ok || fields["password"] == "" {
					t.Errorf("expected fields map on 422, got %#v", errObj["fields"])
				}
			} else if _, hasFields := errObj["fields"]; hasFields {
				t.Errorf("unexpected fields on non-422 status: %#v", errObj["fields"])
			}

			if code == apperr.CodeRateLimited {
				if ra := rec.Header().Get("Retry-After"); ra != "13" {
					t.Errorf("Retry-After = %q, want 13", ra)
				}
			}
		})
	}
}

func TestWriteErrorUnknownBecomesInternal(t *testing.T) {
	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/test", nil)
	RequestID(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		WriteError(w, r, errors.New("db password=supersecret"))
	})).ServeHTTP(rec, req)

	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, want 500", rec.Code)
	}
	var env errorEnvelope
	if err := json.Unmarshal(rec.Body.Bytes(), &env); err != nil {
		t.Fatal(err)
	}
	if env.Error.Code != apperr.CodeInternal {
		t.Errorf("code = %q, want internal", env.Error.Code)
	}
	if env.Error.Message != "Beklenmeyen bir hata oluştu. Biraz sonra yeniden dene." {
		t.Errorf("message = %q", env.Error.Message)
	}
}
