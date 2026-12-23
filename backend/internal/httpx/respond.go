package httpx

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"math"
	"net/http"
	"strconv"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

type errorEnvelope struct {
	Error     errorBody `json:"error"`
	RequestID string    `json:"request_id"`
}

type errorBody struct {
	Code    apperr.Code       `json:"code"`
	Message string            `json:"message"`
	Fields  map[string]string `json:"fields,omitempty"`
}

// JSON writes status and encodes v as JSON.
func JSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

// NoContent writes HTTP 204 without a body.
func NoContent(w http.ResponseWriter) {
	w.WriteHeader(http.StatusNoContent)
}

// WriteError converts err through apperr.FromError and writes the contract error envelope.
// The cause of a 500 is logged here because the client never sees it.
func WriteError(w http.ResponseWriter, r *http.Request, err error) {
	appErr := apperr.FromError(err)

	if appErr.Status == http.StatusInternalServerError && appErr.Cause != nil && !errors.Is(appErr.Cause, context.Canceled) {
		slog.Default().ErrorContext(r.Context(), "request failed",
			"request_id", RequestIDFromContext(r.Context()),
			"route", routePattern(r),
			"error", appErr.Cause,
		)
	}

	if appErr.Status == http.StatusTooManyRequests {
		secs := int(math.Ceil(appErr.RetryAfter.Seconds()))
		if secs < 1 {
			secs = 1
		}
		w.Header().Set("Retry-After", strconv.Itoa(secs))
	}

	var fields map[string]string
	if appErr.Status == http.StatusUnprocessableEntity && len(appErr.Fields) > 0 {
		fields = appErr.Fields
	}

	JSON(w, appErr.Status, errorEnvelope{
		Error: errorBody{
			Code:    appErr.Code,
			Message: appErr.Message,
			Fields:  fields,
		},
		RequestID: RequestIDFromContext(r.Context()),
	})
}
