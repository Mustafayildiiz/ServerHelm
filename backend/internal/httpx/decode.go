package httpx

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

// MaxBodyBytes is the maximum allowed JSON request body size (1 MiB).
const MaxBodyBytes int64 = 1 << 20

// DecodeJSON decodes a single JSON value from r.Body into dst.
// Unknown fields are ignored. Empty, malformed, trailing, or oversized bodies
// return 400 bad_request.
func DecodeJSON(w http.ResponseWriter, r *http.Request, dst any) error {
	if r.Body == nil {
		return apperr.New(apperr.CodeBadRequest)
	}
	r.Body = http.MaxBytesReader(w, r.Body, MaxBodyBytes)
	dec := json.NewDecoder(r.Body)
	if err := dec.Decode(dst); err != nil {
		return apperr.Wrap(apperr.CodeBadRequest, err)
	}
	var trailing any
	if err := dec.Decode(&trailing); !errors.Is(err, io.EOF) {
		return apperr.New(apperr.CodeBadRequest)
	}
	return nil
}

// ParseUUID parses a UUID path or query parameter, returning 400 bad_request on error.
func ParseUUID(raw string) (uuid.UUID, error) {
	id, err := uuid.Parse(raw)
	if err != nil {
		return uuid.Nil, apperr.Wrap(apperr.CodeBadRequest, err)
	}
	return id, nil
}

// Optional is a PATCH body field that tells a missing field from an explicit null.
type Optional[T any] struct {
	Set   bool // the field was present
	Value *T   // nil when it was null
}

// UnmarshalJSON implements json.Unmarshaler. It is only called for present fields.
func (o *Optional[T]) UnmarshalJSON(data []byte) error {
	o.Set = true
	return json.Unmarshal(data, &o.Value)
}
