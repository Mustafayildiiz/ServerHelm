// Package terminal connects phones with the terminal program on a server. Sessions are
// kept in memory, because the backend runs as a single instance. What passes through is
// never stored or logged (docs/20-terminal.md).
package terminal

import (
	"context"
	"encoding/json"
	"errors"
	"sync"
	"sync/atomic"
	"time"

	"github.com/coder/websocket"
	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

// Limits from docs/20-terminal.md.
const (
	ConnectTimeout = 30 * time.Second
	IdleTimeout    = 10 * time.Minute
	MaxDuration    = 4 * time.Hour
	maxPerServer   = 3
	maxMessage     = 64 << 10
	queueLength    = 4 // of maxMessage each: 256 KB in each direction
	pingInterval   = 30 * time.Second
	pongTimeout    = 60 * time.Second
	// checkInterval leaves time for the check itself within the promised 10 seconds.
	checkInterval = 5 * time.Second
	// closeTimeout bounds how long the last output may take to reach a slow client.
	closeTimeout = 5 * time.Second
)

// Reason says why a session ended.
type Reason string

// Reasons sent to both sides and written to the audit log.
const (
	Exit           Reason = "exit"
	ClosedByUser   Reason = "closed_by_user"
	Idle           Reason = "idle"
	TooLong        Reason = "max_duration"
	AccessRevoked  Reason = "access_revoked"
	ServerOffline  Reason = "server_offline"
	ConnectionLost Reason = "connection_lost"
	NotConnected   Reason = "not_connected"
	Replaced       Reason = "replaced"
	ServerError    Reason = "server_error"
)

// Side is one of the two ends of a session.
type Side int

// The sides of a session.
const (
	User Side = iota
	Host
)

// Errors of Hub.
var (
	ErrLimit    = errors.New("too many terminal sessions on the server")
	ErrNotFound = errors.New("no such terminal session")
)

// Info identifies a session and everything its access depends on.
type Info struct {
	ID         uuid.UUID
	ServerID   uuid.UUID
	ServerName string
	UserID     uuid.UUID
	FamilyID   uuid.UUID
	AgentID    uuid.UUID
}

// Config lists the dependencies of Hub.
type Config struct {
	Clock clock.Clock
	// Allowed reports whether the session may go on. An error counts as a no: access
	// that cannot be checked is not given.
	Allowed func(ctx context.Context, s Info) (bool, error)
	// Ended is called once for each session, after it ended.
	Ended func(ctx context.Context, s Info, reason Reason, duration time.Duration)
}

// Hub holds the open sessions.
type Hub struct {
	cfg     Config
	running sync.WaitGroup

	mu       sync.Mutex
	closed   bool
	sessions map[uuid.UUID]*session
}

// NewHub returns a Hub without sessions.
func NewHub(cfg Config) *Hub {
	return &Hub{cfg: cfg, sessions: map[uuid.UUID]*session{}}
}

type message struct {
	kind websocket.MessageType
	data []byte
}

// end is what a session knows about one of its sides.
type end struct {
	queue    chan message // waits to be sent to this side
	attached bool         // guarded by Hub.mu
	conn     atomic.Pointer[websocket.Conn]
	seen     atomic.Int64 // when it last gave a sign of life
	pinged   time.Time    // only used by watch
	held     atomic.Bool  // its next message waits for the other side
}

type session struct {
	Info
	hub    *Hub
	opened time.Time
	typed  atomic.Int64 // when the user last typed
	ends   [2]*end
	done   chan struct{}
	reason Reason // set before done is closed
}

// Open starts a session. It replaces the one that the user has on the same server.
func (h *Hub) Open(info Info) error {
	now := h.cfg.Clock.Now()
	s := &session{Info: info, hub: h, opened: now, done: make(chan struct{})}
	s.typed.Store(now.UnixNano())
	for i := range s.ends {
		s.ends[i] = &end{queue: make(chan message, queueLength), pinged: now}
	}

	h.mu.Lock()
	defer h.mu.Unlock()
	if h.closed {
		return ErrNotFound
	}
	var old *session
	others := 0
	for _, other := range h.sessions {
		switch {
		case other.ServerID != info.ServerID:
		case other.UserID == info.UserID:
			old = other
		default:
			others++
		}
	}
	if others >= maxPerServer {
		return ErrLimit
	}
	if old != nil {
		old.finishLocked(Replaced)
	}
	h.sessions[info.ID] = s
	h.running.Go(s.watch)
	return nil
}

// Waiting lists the sessions of a server that its terminal program has not joined yet.
func (h *Hub) Waiting(serverID uuid.UUID) []uuid.UUID {
	h.mu.Lock()
	defer h.mu.Unlock()
	out := []uuid.UUID{}
	for id, s := range h.sessions {
		if s.ServerID == serverID && !s.ends[Host].attached {
			out = append(out, id)
		}
	}
	return out
}

// CloseServer ends every session of a server.
func (h *Hub) CloseServer(serverID uuid.UUID, reason Reason) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for _, s := range h.sessions {
		if s.ServerID == serverID {
			s.finishLocked(reason)
		}
	}
}

// Close ends every session and waits until Ended was called for them.
func (h *Hub) Close() {
	h.mu.Lock()
	h.closed = true
	for _, s := range h.sessions {
		s.finishLocked(ConnectionLost)
	}
	h.mu.Unlock()
	h.running.Wait()
}

// Attach connects one side and returns when the session is over. accept is only called
// for a session that exists, passes mine and lacks this side; otherwise the result is
// ErrNotFound, and nothing was written to the client.
func (h *Hub) Attach(id uuid.UUID, side Side, mine func(Info) bool, accept func() (*websocket.Conn, error)) error {
	h.mu.Lock()
	s := h.sessions[id]
	if s == nil || s.ends[side].attached || !mine(s.Info) {
		h.mu.Unlock()
		return ErrNotFound
	}
	s.ends[side].attached = true
	h.mu.Unlock()

	conn, err := accept()
	if err != nil {
		s.finish(ConnectionLost)
		return err
	}
	defer func() { _ = conn.CloseNow() }()
	conn.SetReadLimit(maxMessage)
	s.ends[side].seen.Store(h.cfg.Clock.Now().UnixNano())
	s.ends[side].conn.Store(conn)

	var reading sync.WaitGroup
	reading.Go(func() { s.read(side, conn) })
	s.write(side, conn)
	_ = conn.CloseNow()
	reading.Wait()
	return nil
}

func (s *session) finish(reason Reason) {
	s.hub.mu.Lock()
	defer s.hub.mu.Unlock()
	s.finishLocked(reason)
}

// finishLocked needs Hub.mu. Only the first reason counts.
func (s *session) finishLocked(reason Reason) {
	if s.hub.sessions[s.ID] != s {
		return
	}
	delete(s.hub.sessions, s.ID)
	s.reason = reason
	close(s.done)
}

// read passes on what one side sends. It reads no further while the other side is slow,
// so nothing is dropped.
func (s *session) read(side Side, conn *websocket.Conn) {
	from, to := s.ends[side], s.ends[1-side]
	for {
		kind, data, err := conn.Read(context.Background())
		if err != nil {
			s.finish(reasonOf(side, err))
			return
		}
		now := s.hub.cfg.Clock.Now().UnixNano()
		from.seen.Store(now)
		if kind == websocket.MessageText && !validControl(side, data) {
			continue
		}
		if side == User && kind == websocket.MessageBinary {
			s.typed.Store(now)
		}
		from.held.Store(true)
		select {
		case to.queue <- message{kind, data}:
		case <-s.done:
			return
		}
		from.seen.Store(s.hub.cfg.Clock.Now().UnixNano())
		from.held.Store(false)
	}
}

// reasonOf explains the end of a connection that was not closed from here.
func reasonOf(side Side, err error) Reason {
	status := websocket.CloseStatus(err)
	switch {
	case side == User && status == websocket.StatusNormalClosure:
		return ClosedByUser
	case side == User:
		return ConnectionLost
	case status == websocket.StatusNormalClosure:
		return Exit
	case status == websocket.StatusInternalError:
		return ServerError
	default:
		return ServerOffline
	}
}

// validControl reports whether a text message is one that this side may send.
func validControl(side Side, data []byte) bool {
	var m struct {
		Type string `json:"type"`
		Cols int    `json:"cols"`
		Rows int    `json:"rows"`
	}
	if json.Unmarshal(data, &m) != nil {
		return false
	}
	if side == Host {
		return m.Type == "ready"
	}
	valid := func(n int) bool { return n >= 2 && n <= 500 }
	return m.Type == "resize" && valid(m.Cols) && valid(m.Rows)
}

// write sends one side what the other one said. After the end it still sends what is
// left, and then the reason.
func (s *session) write(side Side, conn *websocket.Conn) {
	queue := s.ends[side].queue
	sending, cancel := context.WithCancel(context.Background())
	defer cancel()
	// A write that hangs must not outlive the session by more than closeTimeout.
	stop := make(chan struct{})
	defer close(stop)
	go func() {
		select {
		case <-stop:
			return
		case <-s.done:
		}
		limit := time.NewTimer(closeTimeout)
		defer limit.Stop()
		select {
		case <-stop:
		case <-limit.C:
			cancel()
		}
	}()

	for over := false; !over; {
		select {
		case m := <-queue:
			if conn.Write(sending, m.kind, m.data) != nil {
				over = true
				s.finish(reasonOf(side, errBroken))
			}
		case <-s.done:
			over = true
		}
	}
	<-s.done
	for {
		select {
		case m := <-queue:
			if conn.Write(sending, m.kind, m.data) != nil {
				return
			}
			continue
		default:
		}
		break
	}
	last, _ := json.Marshal(struct {
		Type   string `json:"type"`
		Reason Reason `json:"reason"`
	}{"closed", s.reason})
	if conn.Write(sending, websocket.MessageText, last) == nil {
		_ = conn.Close(websocket.StatusNormalClosure, "")
	}
}

var errBroken = errors.New("connection broken")

// watch enforces the limits until the session ends.
func (s *session) watch() {
	clk := s.hub.cfg.Clock
	for over := false; !over; {
		timer := clk.NewTimer(checkInterval)
		select {
		case <-s.done:
			over = true
		case <-timer.C:
			if reason := s.overdue(clk.Now()); reason != "" {
				s.finish(reason)
			}
		}
		timer.Stop()
	}
	ctx, cancel := context.WithTimeout(context.Background(), closeTimeout)
	defer cancel()
	s.hub.cfg.Ended(ctx, s.Info, s.reason, clk.Now().Sub(s.opened))
}

// overdue returns why the session has to end now, or "".
func (s *session) overdue(now time.Time) Reason {
	since := func(nanos int64) time.Duration { return now.Sub(time.Unix(0, nanos)) }
	switch {
	case now.Sub(s.opened) >= MaxDuration:
		return TooLong
	case since(s.typed.Load()) >= IdleTimeout:
		return Idle
	}
	for _, e := range s.ends {
		conn := e.conn.Load()
		switch {
		case conn == nil:
			if now.Sub(s.opened) >= ConnectTimeout {
				return NotConnected
			}
		case e.held.Load(): // alive, but not read from at the moment
		case since(e.seen.Load()) >= pongTimeout:
			return ConnectionLost
		case now.Sub(e.pinged) >= pingInterval:
			e.pinged = now
			go s.ping(e, conn)
		}
	}
	ctx, cancel := context.WithTimeout(context.Background(), closeTimeout)
	defer cancel()
	if ok, err := s.hub.cfg.Allowed(ctx, s.Info); err != nil || !ok {
		return AccessRevoked
	}
	return ""
}

func (s *session) ping(e *end, conn *websocket.Conn) {
	ctx, cancel := context.WithTimeout(context.Background(), pongTimeout)
	defer cancel()
	if conn.Ping(ctx) == nil {
		e.seen.Store(s.hub.cfg.Clock.Now().UnixNano())
	}
}
