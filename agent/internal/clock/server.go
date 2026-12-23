package clock

import (
	"context"
	"sync"
	"time"
)

// Server estimates the time of the backend, because the clock of the machine
// may be wrong. It is safe for concurrent use.
type Server struct {
	local Clock
	known chan struct{} // closed by the first Sync

	mu     sync.Mutex
	synced bool
	offset time.Duration
}

// NewServer returns an estimate that needs a Sync before it can be used.
func NewServer(local Clock) *Server {
	return &Server{local: local, known: make(chan struct{})}
}

// Sync takes over the time that the backend sent in answer to a request.
// sentAt is the local time at which the request was sent, not at which it was
// answered. The estimate is therefore ahead of the backend by up to one round
// trip, and an expired command is never taken for a valid one.
func (s *Server) Sync(sentAt, serverTime time.Time) {
	if serverTime.IsZero() {
		return // missing in the response
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.offset = serverTime.Sub(sentAt)
	if !s.synced {
		s.synced = true
		close(s.known)
	}
}

// Wait blocks until the time of the backend is known.
func (s *Server) Wait(ctx context.Context) error {
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-s.known:
		return nil
	}
}

// Now returns the estimated time of the backend in UTC. Without a Sync that is
// the local time.
func (s *Server) Now() time.Time {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.local.Now().Add(s.offset).UTC()
}
