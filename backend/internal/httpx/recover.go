package httpx

import (
	"log/slog"
	"net/http"
	"runtime/debug"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

// Recover catches panics from downstream handlers, logs them without exposing
// raw paths, headers, or bodies, and responds with 500 internal.
func Recover(logger *slog.Logger) func(http.Handler) http.Handler {
	if logger == nil {
		logger = slog.Default()
	}
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			defer func() {
				if rec := recover(); rec != nil {
					logger.Error("http handler panicked",
						"request_id", RequestIDFromContext(r.Context()),
						"method", r.Method,
						"route", routePattern(r),
						"panic", rec,
						"stack", string(debug.Stack()),
					)
					WriteError(w, r, apperr.New(apperr.CodeInternal))
				}
			}()
			next.ServeHTTP(w, r)
		})
	}
}

func routePattern(r *http.Request) string {
	if r.Pattern != "" {
		return r.Pattern
	}
	return "unmatched"
}
