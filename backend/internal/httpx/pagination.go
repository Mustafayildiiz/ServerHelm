package httpx

import (
	"encoding/base64"
	"encoding/json"
	"net/http"
	"strconv"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

const (
	// DefaultLimit is the default page size for paginated endpoints.
	DefaultLimit = 50
	// MaxLimit is the maximum page size accepted for paginated endpoints.
	MaxLimit = 100
)

// Cursor encodes a stable descending pagination position (timestamp + id).
type Cursor struct {
	Time time.Time `json:"t"`
	ID   uuid.UUID `json:"id"`
}

// PageParams holds parsed limit and optional cursor query parameters.
type PageParams struct {
	Limit  int
	Cursor *Cursor
}

// Page is the standard cursor-paginated response envelope.
type Page[T any] struct {
	Items      []T     `json:"items"`
	NextCursor *string `json:"next_cursor"`
}

// NewPage returns a Page ensuring Items is serialized as [] instead of null when empty.
func NewPage[T any](items []T, nextCursor *string) Page[T] {
	if items == nil {
		items = []T{}
	}
	return Page[T]{
		Items:      items,
		NextCursor: nextCursor,
	}
}

// EncodeCursor serializes a pagination cursor into a URL-safe string.
func EncodeCursor(t time.Time, id uuid.UUID) string {
	raw, _ := json.Marshal(Cursor{Time: t.UTC(), ID: id})
	return base64.RawURLEncoding.EncodeToString(raw)
}

// DecodeCursor parses a cursor produced by EncodeCursor.
func DecodeCursor(encoded string) (Cursor, error) {
	raw, err := base64.RawURLEncoding.DecodeString(encoded)
	if err != nil {
		return Cursor{}, apperr.Wrap(apperr.CodeBadRequest, err)
	}
	var c Cursor
	if err := json.Unmarshal(raw, &c); err != nil || c.Time.IsZero() || c.ID == uuid.Nil {
		return Cursor{}, apperr.New(apperr.CodeBadRequest)
	}
	c.Time = c.Time.UTC()
	return c, nil
}

// ParsePageParams reads ?limit= and ?cursor= from r.
// Values above MaxLimit are clamped to MaxLimit; invalid values return 400 bad_request.
func ParsePageParams(r *http.Request) (PageParams, error) {
	q := r.URL.Query()
	params := PageParams{Limit: DefaultLimit}

	if rawLimit := q.Get("limit"); rawLimit != "" {
		n, err := strconv.Atoi(rawLimit)
		if err != nil || n <= 0 {
			return PageParams{}, apperr.New(apperr.CodeBadRequest)
		}
		if n > MaxLimit {
			n = MaxLimit
		}
		params.Limit = n
	}

	if rawCursor := q.Get("cursor"); rawCursor != "" {
		c, err := DecodeCursor(rawCursor)
		if err != nil {
			return PageParams{}, err
		}
		params.Cursor = &c
	}

	return params, nil
}
