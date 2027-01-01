package ping

import (
	"context"
	"net"
	"net/url"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

// wait returns the first result after the running measurement.
func wait(t *testing.T, m *Meter) *int64 {
	t.Helper()
	for range 1000 {
		m.mu.Lock()
		running, latest := m.running, m.latest
		m.mu.Unlock()
		if !running {
			return latest
		}
		<-time.After(5 * time.Millisecond)
	}
	t.Fatal("the measurement did not end")
	return nil
}

func address(t *testing.T, raw string) *url.URL {
	t.Helper()
	u, err := url.Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	return u
}

func TestMeter(t *testing.T) {
	listener, err := (&net.ListenConfig{}).Listen(t.Context(), "tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	m := New(address(t, "http://"+listener.Addr().String()), clock.System{})
	if got := m.Next(t.Context()); got != nil {
		t.Errorf("first result = %d, want none yet", *got)
	}
	if got := wait(t, m); got == nil || *got < 1 || *got > 3000 {
		t.Errorf("result = %v, want 1 to 3000 ms", got)
	}

	// A failure replaces the old value.
	_ = listener.Close()
	if got := m.Next(t.Context()); got == nil {
		t.Error("the finished result was not returned")
	}
	if got := wait(t, m); got != nil {
		t.Errorf("result without a server = %d, want none", *got)
	}
}

func TestOnlyOneMeasurementRuns(t *testing.T) {
	old := int64(7)
	m := &Meter{host: "localhost", port: "1", running: true, latest: &old}
	for range 3 {
		if got := m.Next(context.Background()); got == nil || *got != 7 {
			t.Errorf("result = %v, want the last finished one", got)
		}
	}
}

func TestPorts(t *testing.T) {
	for raw, want := range map[string]string{
		"https://example.test": "443", "http://localhost": "80", "https://example.test:8443": "8443",
	} {
		if got := New(address(t, raw), clock.System{}).port; got != want {
			t.Errorf("%s: port %s, want %s", raw, got, want)
		}
	}
}
