package httpx

import (
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

func TestParsePageParamsAndCursor(t *testing.T) {
	// Defaults.
	p, err := ParsePageParams(httptest.NewRequest(http.MethodGet, "/items", nil))
	if err != nil || p.Limit != DefaultLimit || p.Cursor != nil {
		t.Fatalf("defaults = (%+v, %v)", p, err)
	}

	// Clamping > 100.
	p, err = ParsePageParams(httptest.NewRequest(http.MethodGet, "/items?limit=999", nil))
	if err != nil || p.Limit != MaxLimit {
		t.Fatalf("clamped limit = (%d, %v), want %d", p.Limit, err, MaxLimit)
	}

	// Cursor round-trip.
	ts := time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)
	id := uuid.MustParse("10000000-0000-0000-0000-000000000001")
	tok := EncodeCursor(ts, id)
	p, err = ParsePageParams(httptest.NewRequest(http.MethodGet, "/items?limit=20&cursor="+tok, nil))
	if err != nil || p.Limit != 20 || p.Cursor == nil || !p.Cursor.Time.Equal(ts) || p.Cursor.ID != id {
		t.Fatalf("cursor round-trip = (%+v, %v)", p, err)
	}

	// Invalid values.
	for _, target := range []string{"/items?limit=0", "/items?limit=abc", "/items?cursor=!!!"} {
		if _, err := ParsePageParams(httptest.NewRequest(http.MethodGet, target, nil)); !errors.Is(err, apperr.ErrBadRequest) {
			t.Errorf("%s: err = %v, want bad_request", target, err)
		}
	}
}

func TestNewPageSerializesEmptySlice(t *testing.T) {
	page := NewPage[string](nil, nil)
	b, err := json.Marshal(page)
	if err != nil {
		t.Fatal(err)
	}
	if string(b) != `{"items":[],"next_cursor":null}` {
		t.Fatalf("json = %s", b)
	}
}
