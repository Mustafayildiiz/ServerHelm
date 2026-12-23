package apitest

import (
	"strings"
	"sync"
	"testing"
	"time"
)

// Output is a concurrency-safe io.Writer that collects logs or terminal output
// and lets a test wait for a text to appear.
type Output struct {
	mu      sync.Mutex
	buf     strings.Builder
	changed chan struct{}
}

// Write implements io.Writer.
func (o *Output) Write(p []byte) (int, error) {
	o.mu.Lock()
	defer o.mu.Unlock()
	if o.changed != nil {
		close(o.changed)
		o.changed = nil
	}
	return o.buf.Write(p)
}

// String returns everything written so far.
func (o *Output) String() string {
	o.mu.Lock()
	defer o.mu.Unlock()
	return o.buf.String()
}

// WaitFor blocks until text was written at least n times.
func (o *Output) WaitFor(t testing.TB, text string, n int) {
	t.Helper()
	timeout := time.After(eventTimeout)
	for {
		o.mu.Lock()
		count := strings.Count(o.buf.String(), text)
		if o.changed == nil {
			o.changed = make(chan struct{})
		}
		changed := o.changed
		o.mu.Unlock()
		if count >= n {
			return
		}
		select {
		case <-changed:
		case <-timeout:
			t.Fatalf("%q was written %d times, want %d; output:\n%s", text, count, n, o.String())
		}
	}
}
