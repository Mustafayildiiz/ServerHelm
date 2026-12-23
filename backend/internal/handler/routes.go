package handler

import (
	"context"
	"net/http"
	"net/netip"
	"slices"
	"strings"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

// Access says who may call a route before any permission check.
type Access int

const (
	// AccessVerified requires a signed-in user with a verified e-mail. It is the
	// zero value, so a route that forgets to choose gets the strictest level.
	AccessVerified Access = iota
	// AccessSignedIn also admits users who have not verified their e-mail yet.
	AccessSignedIn
	// AccessPublic needs no token.
	AccessPublic
)

// Route describes one /api/v1 endpoint. http.ServeMux cannot list its patterns,
// so this table is what tests scan to prove every route is protected.
type Route struct {
	Method string
	Path   string
	Access Access
	// Limit is an optional per-route rate limit, applied before authentication.
	Limit   func(http.Handler) http.Handler
	Handler http.HandlerFunc
}

const (
	userRequestLimit  = 300
	userRequestWindow = time.Minute
)

// API serves the /api/v1 endpoints.
type API struct {
	accounts     *service.Accounts
	servers      *service.Servers
	clk          clock.Clock
	trustCF      bool
	userRequests *httpx.RateLimiter
	routes       []Route
}

// Config lists the dependencies of API.
type Config struct {
	Accounts       *service.Accounts
	Servers        *service.Servers
	Clock          clock.Clock
	TrustCFHeaders bool
}

// NewAPI builds the /api/v1 route table.
func NewAPI(cfg Config) *API {
	a := &API{
		accounts:     cfg.Accounts,
		servers:      cfg.Servers,
		clk:          cfg.Clock,
		trustCF:      cfg.TrustCFHeaders,
		userRequests: httpx.NewRateLimiter(cfg.Clock, userRequestLimit, userRequestWindow),
	}
	a.routes = slices.Concat(a.accountRoutes(), a.serverRoutes())
	return a
}

// Routes returns the registered route table.
func (a *API) Routes() []Route {
	return a.routes
}

// Register adds every route to mux.
func (a *API) Register(mux *http.ServeMux) {
	for _, rt := range a.routes {
		var h http.Handler = rt.Handler
		if rt.Access != AccessPublic {
			h = a.requireUser(rt.Access, h)
		}
		if rt.Limit != nil {
			h = rt.Limit(h)
		}
		mux.Handle(rt.Method+" "+rt.Path, h)
	}
}

// limitByIP returns a per-client-IP rate limit for one route.
func (a *API) limitByIP(limit int, window time.Duration) func(http.Handler) http.Handler {
	return httpx.RateLimit(httpx.NewRateLimiter(a.clk, limit, window), func(r *http.Request) string {
		return httpx.ClientIP(r, a.trustCF)
	})
}

type principalKey struct{}

// requireUser authenticates the bearer token and enforces access. It wraps
// individual routes, not the mux: AccessLog reads the pattern the mux sets on
// the request it passed down, and WithContext below makes a copy.
func (a *API) requireUser(access Access, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		scheme, raw, _ := strings.Cut(r.Header.Get("Authorization"), " ")
		if !strings.EqualFold(scheme, "Bearer") || raw == "" {
			httpx.WriteError(w, r, apperr.ErrUnauthorized)
			return
		}
		p, err := a.accounts.Authenticate(r.Context(), raw)
		if err != nil {
			httpx.WriteError(w, r, err)
			return
		}
		if ok, retryAfter := a.userRequests.Allow(p.User.ID.String()); !ok {
			httpx.WriteError(w, r, apperr.RateLimited(retryAfter))
			return
		}
		if access == AccessVerified && !p.EmailVerified() {
			httpx.WriteError(w, r, apperr.New(apperr.CodeEmailNotVerified))
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), principalKey{}, p)))
	})
}

// principal returns the caller stored by requireUser.
func principal(r *http.Request) service.Principal {
	p, _ := r.Context().Value(principalKey{}).(service.Principal)
	return p
}

// actor identifies the caller for audit records.
func (a *API) actor(r *http.Request) service.Actor {
	return service.Actor{UserID: principal(r).User.ID, IP: a.clientAddr(r)}
}

// clientAddr returns the caller's address for audit records, or nil if unknown.
func (a *API) clientAddr(r *http.Request) *netip.Addr {
	addr, err := netip.ParseAddr(httpx.ClientIP(r, a.trustCF))
	if err != nil {
		return nil
	}
	addr = addr.Unmap().WithZone("")
	return &addr
}
