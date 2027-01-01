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
	// AccessAgent requires the key of a paired agent.
	AccessAgent
	// AccessTerminal requires the key of a server's terminal program.
	AccessTerminal
	// AccessPairing requires a pairing secret, which the handler itself checks.
	AccessPairing
)

// Route describes one endpoint. http.ServeMux cannot list its patterns, so the
// route tables are what tests scan to prove every route is protected.
type Route struct {
	Method string
	Path   string
	Access Access
	// Limit is an optional per-route rate limit, applied before authentication.
	Limit func(http.Handler) http.Handler
	// UserLimit is an optional per-route rate limit, applied after authentication.
	UserLimit func(http.Handler) http.Handler
	Handler   http.HandlerFunc
}

const (
	userRequestLimit  = 300
	userRequestWindow = time.Minute
)

// API serves the /api/v1 endpoints for users and the /agent/v1 endpoints for agents.
type API struct {
	accounts      *service.Accounts
	servers       *service.Servers
	agents        *service.Agents
	members       *service.Members
	services      *service.Services
	commands      *service.Commands
	metrics       *service.Metrics
	alerts        *service.Alerts
	notifications *service.Notifications
	audit         *service.Audit
	reports       *service.Reports
	terminals     *service.Terminals
	clk           clock.Clock
	trustCF       bool
	userRequests  *httpx.RateLimiter
	userTable     []Route
	agentTable    []Route
}

// Config lists the dependencies of API.
type Config struct {
	Accounts       *service.Accounts
	Servers        *service.Servers
	Agents         *service.Agents
	Members        *service.Members
	Services       *service.Services
	Commands       *service.Commands
	Metrics        *service.Metrics
	Alerts         *service.Alerts
	Notifications  *service.Notifications
	Audit          *service.Audit
	Reports        *service.Reports
	Terminals      *service.Terminals
	Clock          clock.Clock
	TrustCFHeaders bool
}

// NewAPI builds the route tables.
func NewAPI(cfg Config) *API {
	a := &API{
		accounts:      cfg.Accounts,
		servers:       cfg.Servers,
		agents:        cfg.Agents,
		members:       cfg.Members,
		services:      cfg.Services,
		commands:      cfg.Commands,
		metrics:       cfg.Metrics,
		alerts:        cfg.Alerts,
		notifications: cfg.Notifications,
		audit:         cfg.Audit,
		reports:       cfg.Reports,
		terminals:     cfg.Terminals,
		clk:           cfg.Clock,
		trustCF:       cfg.TrustCFHeaders,
		userRequests:  httpx.NewRateLimiter(cfg.Clock, userRequestLimit, userRequestWindow),
	}
	a.userTable = slices.Concat(a.accountRoutes(), a.serverRoutes(), a.memberRoutes(), a.inviteRoutes(), a.serviceRoutes(), a.commandRoutes(), a.metricRoutes(),
		a.alertRoutes(), a.notificationRoutes(), a.auditRoutes(), a.reportRoutes(), a.terminalRoutes())
	a.agentTable = slices.Concat(a.agentRoutes(), a.terminalAgentRoutes())
	return a
}

// Routes returns the /api/v1 route table.
func (a *API) Routes() []Route {
	return a.userTable
}

// AgentRoutes returns the /agent/v1 route table.
func (a *API) AgentRoutes() []Route {
	return a.agentTable
}

// Register adds every route to mux.
func (a *API) Register(mux *http.ServeMux) {
	for _, rt := range slices.Concat(a.userTable, a.agentTable) {
		var h http.Handler = rt.Handler
		if rt.UserLimit != nil {
			h = rt.UserLimit(h)
		}
		switch rt.Access {
		case AccessPublic, AccessPairing:
		case AccessAgent:
			h = a.requireAgent(h)
		case AccessTerminal:
			h = a.requireTerminal(h)
		default:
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

// limitByUser returns a per-user rate limit for one route that requires a user.
func (a *API) limitByUser(limit int, window time.Duration) func(http.Handler) http.Handler {
	return httpx.RateLimit(httpx.NewRateLimiter(a.clk, limit, window), func(r *http.Request) string {
		return principal(r).User.ID.String()
	})
}

// bearerToken returns the token of the Authorization header, or "".
func bearerToken(r *http.Request) string {
	scheme, raw, _ := strings.Cut(r.Header.Get("Authorization"), " ")
	if !strings.EqualFold(scheme, "Bearer") {
		return ""
	}
	return raw
}

type principalKey struct{}

// requireUser authenticates the bearer token and enforces access. It wraps
// individual routes, not the mux: AccessLog reads the pattern the mux sets on
// the request it passed down, and WithContext below makes a copy.
func (a *API) requireUser(access Access, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		p, err := a.accounts.Authenticate(r.Context(), bearerToken(r))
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
