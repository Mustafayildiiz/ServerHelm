package httpx

import (
	"log/slog"
	"net/http"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

type statusRecorder struct {
	http.ResponseWriter
	status int
	bytes  int
}

func (sr *statusRecorder) WriteHeader(code int) {
	sr.status = code
	sr.ResponseWriter.WriteHeader(code)
}

func (sr *statusRecorder) Write(b []byte) (int, error) {
	n, err := sr.ResponseWriter.Write(b)
	sr.bytes += n
	return n, err
}

func (sr *statusRecorder) Unwrap() http.ResponseWriter {
	return sr.ResponseWriter
}

// AccessLog logs every HTTP request as structured JSON using the matched route
// pattern (never the raw URL path, query string, Authorization header, or body).
func AccessLog(logger *slog.Logger, clk clock.Clock, trustCFHeaders bool) func(http.Handler) http.Handler {
	if logger == nil {
		logger = slog.Default()
	}
	if clk == nil {
		clk = clock.System{}
	}
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			start := clk.Now()
			rec := &statusRecorder{ResponseWriter: w, status: http.StatusOK}

			next.ServeHTTP(rec, r)

			durationMS := clk.Now().Sub(start).Milliseconds()
			logger.Info("http request",
				"request_id", RequestIDFromContext(r.Context()),
				"method", r.Method,
				"route", routePattern(r),
				"status", rec.status,
				"bytes", rec.bytes,
				"duration_ms", durationMS,
				"ip", ClientIP(r, trustCFHeaders),
			)
		})
	}
}
