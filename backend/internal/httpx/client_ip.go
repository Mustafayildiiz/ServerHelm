package httpx

import (
	"net"
	"net/http"
	"net/netip"
	"strings"
)

// ClientIP returns the caller's IP address.
// CF-Connecting-IP is trusted only when trustCFHeaders is true and contains a valid IP.
func ClientIP(r *http.Request, trustCFHeaders bool) string {
	if trustCFHeaders {
		if raw := strings.TrimSpace(r.Header.Get("CF-Connecting-IP")); raw != "" {
			if addr, err := netip.ParseAddr(raw); err == nil {
				return addr.String()
			}
		}
	}

	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		host = r.RemoteAddr
	}
	if addr, err := netip.ParseAddr(strings.TrimSpace(host)); err == nil {
		return addr.String()
	}
	return host
}
