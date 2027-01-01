// Package ping measures how long a connection to the backend takes.
package ping

import (
	"context"
	"net"
	"net/http"
	"net/url"
	"sync"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

const (
	lookupTimeout  = 5 * time.Second
	connectTimeout = 3 * time.Second
)

// Meter measures in the background, so that a heartbeat never waits for it.
type Meter struct {
	clock      clock.Clock
	host, port string

	mu      sync.Mutex
	running bool
	latest  *int64
}

// New returns a meter for the host of server. Behind a proxy there is no direct
// connection to measure, so its result is always unknown.
func New(server *url.URL, clk clock.Clock) *Meter {
	proxy, err := http.ProxyFromEnvironment(&http.Request{URL: server})
	if err != nil || proxy != nil {
		return &Meter{}
	}
	port := server.Port()
	if port == "" {
		port = "443"
		if server.Scheme == "http" {
			port = "80"
		}
	}
	return &Meter{clock: clk, host: server.Hostname(), port: port}
}

// Next returns the last finished measurement in milliseconds and starts another
// one. It is nil if there is none yet or the last one failed.
func (m *Meter) Next(ctx context.Context) *int64 {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.host != "" && !m.running {
		m.running = true
		go func() {
			result := m.measure(ctx)
			m.mu.Lock()
			defer m.mu.Unlock()
			m.running, m.latest = false, result
		}()
	}
	return m.latest
}

func (m *Meter) measure(ctx context.Context) *int64 {
	lookup, cancelLookup := context.WithTimeout(ctx, lookupTimeout)
	defer cancelLookup()
	addresses, err := net.DefaultResolver.LookupHost(lookup, m.host)
	if err != nil {
		return nil
	}
	connect, cancelConnect := context.WithTimeout(ctx, connectTimeout)
	defer cancelConnect()
	for _, address := range addresses {
		start := m.clock.Now()
		conn, err := (&net.Dialer{}).DialContext(connect, "tcp", net.JoinHostPort(address, m.port))
		if err != nil {
			continue // without IPv6, for example
		}
		passed := m.clock.Now().Sub(start)
		_ = conn.Close()
		ms := min(max(passed.Round(time.Millisecond).Milliseconds(), 1), connectTimeout.Milliseconds())
		return &ms
	}
	return nil
}
