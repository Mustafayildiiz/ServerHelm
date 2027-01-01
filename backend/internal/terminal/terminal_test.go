package terminal

import (
	"bytes"
	"context"
	"errors"
	"math/rand/v2"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/coder/websocket"
	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

type ended struct {
	id       uuid.UUID
	reason   Reason
	duration time.Duration
}

type env struct {
	t       *testing.T
	hub     *Hub
	clk     *clock.Fake
	url     string
	allowed atomic.Bool
	ended   chan ended
}

func newEnv(t *testing.T) *env {
	t.Helper()
	e := &env{t: t, clk: clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC)), ended: make(chan ended, 10)}
	e.allowed.Store(true)
	e.hub = NewHub(Config{
		Clock:   e.clk,
		Allowed: func(context.Context, Info) (bool, error) { return e.allowed.Load(), nil },
		Ended: func(_ context.Context, s Info, reason Reason, d time.Duration) {
			e.ended <- ended{s.ID, reason, d}
		},
	})
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		side := User
		if r.URL.Query().Has("host") {
			side = Host
		}
		err := e.hub.Attach(uuid.MustParse(r.URL.Path[1:]), side, func(Info) bool { return !r.URL.Query().Has("stranger") },
			func() (*websocket.Conn, error) { return websocket.Accept(w, r, nil) })
		if errors.Is(err, ErrNotFound) {
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	e.url = srv.URL + "/"
	t.Cleanup(func() {
		e.hub.Close()
		srv.Close()
	})
	return e
}

func (e *env) ctx() context.Context {
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	e.t.Cleanup(cancel)
	return ctx
}

func (e *env) open(server, user uuid.UUID) uuid.UUID {
	e.t.Helper()
	id := uuid.New()
	if err := e.hub.Open(Info{ID: id, ServerID: server, UserID: user}); err != nil {
		e.t.Fatal(err)
	}
	return id
}

func (e *env) dial(id uuid.UUID, query string) *websocket.Conn {
	e.t.Helper()
	c, _, err := websocket.Dial(e.ctx(), e.url+id.String()+query, nil) //nolint:bodyclose // not needed, see Dial
	if err != nil {
		e.t.Fatal(err)
	}
	c.SetReadLimit(1 << 20)
	e.t.Cleanup(func() { _ = c.CloseNow() })
	return c
}

func (e *env) connected() (id uuid.UUID, user, host *websocket.Conn) {
	e.t.Helper()
	id = e.open(uuid.New(), uuid.New())
	return id, e.dial(id, ""), e.dial(id, "?host")
}

func (e *env) send(c *websocket.Conn, kind websocket.MessageType, data string) {
	e.t.Helper()
	if err := c.Write(e.ctx(), kind, []byte(data)); err != nil {
		e.t.Fatal(err)
	}
}

func (e *env) want(c *websocket.Conn, kind websocket.MessageType, data string) {
	e.t.Helper()
	k, got, err := c.Read(e.ctx())
	if err != nil || k != kind || string(got) != data {
		e.t.Fatalf("message = %v %q, %v; want %v %q", k, got, err, kind, data)
	}
}

func (e *env) wantClosed(c *websocket.Conn, reason Reason) {
	e.t.Helper()
	e.want(c, websocket.MessageText, `{"type":"closed","reason":"`+string(reason)+`"}`)
	if _, _, err := c.Read(e.ctx()); websocket.CloseStatus(err) != websocket.StatusNormalClosure {
		e.t.Fatalf("after the last message: %v", err)
	}
}

func (e *env) wantEnded(id uuid.UUID, reason Reason) ended {
	e.t.Helper()
	select {
	case got := <-e.ended:
		if got.id != id || got.reason != reason {
			e.t.Fatalf("ended = %+v, want %v %s", got, id, reason)
		}
		return got
	case <-time.After(20 * time.Second):
		e.t.Fatalf("session did not end with %s", reason)
		return ended{}
	}
}

// advance moves the time in steps in which every session looks at its limits.
func (e *env) advance(d time.Duration, sessions int) {
	e.t.Helper()
	for ; d > 0; d -= checkInterval {
		if err := e.clk.AwaitTimers(e.ctx(), sessions); err != nil {
			e.t.Fatal(err)
		}
		e.clk.Advance(checkInterval)
	}
}

func TestMessagesPassUnchanged(t *testing.T) {
	e := newEnv(t)
	id := e.open(uuid.New(), uuid.New())
	user := e.dial(id, "")
	// Sent before the program is there.
	e.send(user, websocket.MessageText, `{"type":"resize","cols":80,"rows":24}`)
	e.send(user, websocket.MessageBinary, "ls\r")
	host := e.dial(id, "?host")
	e.want(host, websocket.MessageText, `{"type":"resize","cols":80,"rows":24}`)
	e.want(host, websocket.MessageBinary, "ls\r")

	e.send(host, websocket.MessageText, `{"type":"ready"}`)
	e.want(user, websocket.MessageText, `{"type":"ready"}`)
	broken := "\xff\xfe\x00 ğüş \xc3"
	e.send(host, websocket.MessageBinary, broken)
	e.want(user, websocket.MessageBinary, broken)
}

func TestUnknownControlMessagesAreDropped(t *testing.T) {
	e := newEnv(t)
	_, user, host := e.connected()
	for _, text := range []string{
		`{"type":"resize","cols":1,"rows":24}`, `{"type":"resize","cols":80,"rows":501}`,
		`{"type":"ready"}`, `{"type":"closed","reason":"exit"}`, `no json`,
	} {
		e.send(user, websocket.MessageText, text)
	}
	e.send(user, websocket.MessageBinary, "x")
	e.want(host, websocket.MessageBinary, "x")
	e.send(host, websocket.MessageText, `{"type":"closed","reason":"exit"}`)
	e.send(host, websocket.MessageBinary, "y")
	e.want(user, websocket.MessageBinary, "y")
}

func TestSlowReceiverLosesNothing(t *testing.T) {
	e := newEnv(t)
	id, user, host := e.connected()
	data := make([]byte, 24<<20)
	random := rand.NewChaCha8([32]byte{1})
	_, _ = random.Read(data)
	go func() {
		for rest := data; len(rest) > 0; {
			n := min(len(rest), 32<<10)
			if host.Write(context.Background(), websocket.MessageBinary, rest[:n]) != nil {
				return
			}
			rest = rest[n:]
		}
		_ = host.Close(websocket.StatusNormalClosure, "")
	}()
	time.Sleep(200 * time.Millisecond) // everything on the way is full by now
	var got bytes.Buffer
	for got.Len() < len(data) {
		_, part, err := user.Read(e.ctx())
		if err != nil {
			t.Fatalf("after %d bytes: %v", got.Len(), err)
		}
		got.Write(part)
	}
	if !bytes.Equal(got.Bytes(), data) {
		t.Error("the data changed on the way")
	}
	e.wantClosed(user, Exit) // after the last output
	e.wantEnded(id, Exit)
}

func TestEndedByOneSide(t *testing.T) {
	for name, tt := range map[string]struct {
		end    func(user, host *websocket.Conn)
		reason Reason
		user   bool // who is still there to hear the reason
	}{
		"shell ended":  {func(_, h *websocket.Conn) { _ = h.Close(websocket.StatusNormalClosure, "") }, Exit, true},
		"shell failed": {func(_, h *websocket.Conn) { _ = h.Close(websocket.StatusInternalError, "") }, ServerError, true},
		"server gone":  {func(_, h *websocket.Conn) { _ = h.CloseNow() }, ServerOffline, true},
		"user closed":  {func(u, _ *websocket.Conn) { _ = u.Close(websocket.StatusNormalClosure, "") }, ClosedByUser, false},
		"phone gone":   {func(u, _ *websocket.Conn) { _ = u.CloseNow() }, ConnectionLost, false},
		"message too big": {func(u, _ *websocket.Conn) {
			_ = u.Write(context.Background(), websocket.MessageBinary, make([]byte, maxMessage+1))
		}, ConnectionLost, false},
	} {
		t.Run(name, func(t *testing.T) {
			e := newEnv(t)
			id, user, host := e.connected()
			go tt.end(user, host)
			if tt.user {
				e.wantClosed(user, tt.reason)
			} else {
				e.wantClosed(host, tt.reason)
			}
			e.wantEnded(id, tt.reason)
		})
	}
}

// listen answers pings until the connection ends, and returns the last message.
func listen(c *websocket.Conn) <-chan string {
	out := make(chan string, 1)
	go func() {
		last := ""
		for {
			_, data, err := c.Read(context.Background())
			if err != nil {
				out <- last
				return
			}
			last = string(data)
		}
	}()
	return out
}

func wantLast(t *testing.T, last <-chan string, reason Reason) {
	t.Helper()
	select {
	case got := <-last:
		if !strings.Contains(got, `"`+string(reason)+`"`) {
			t.Errorf("last message = %q, want %s", got, reason)
		}
	case <-time.After(20 * time.Second):
		t.Fatal("connection stayed open")
	}
}

func TestNotConnected(t *testing.T) {
	e := newEnv(t)
	id := e.open(uuid.New(), uuid.New())
	user := listen(e.dial(id, ""))
	e.advance(ConnectTimeout, 1)
	wantLast(t, user, NotConnected)
	if got := e.wantEnded(id, NotConnected); got.duration != ConnectTimeout {
		t.Errorf("duration = %v", got.duration)
	}
}

func TestAccessIsCheckedAllTheTime(t *testing.T) {
	e := newEnv(t)
	id, user, host := e.connected()
	u, h := listen(user), listen(host)
	e.allowed.Store(false)
	e.advance(10*time.Second-checkInterval, 1)
	wantLast(t, u, AccessRevoked)
	wantLast(t, h, AccessRevoked)
	e.wantEnded(id, AccessRevoked)
}

func TestLimitsOverTime(t *testing.T) {
	// Only the limits are of interest here, not connections that answer in real time.
	now := time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC)
	hub := NewHub(Config{Allowed: func(context.Context, Info) (bool, error) { return true, nil }})
	for name, tt := range map[string]struct {
		age, typed, seen time.Duration
		held             bool
		want             Reason
	}{
		"fresh":                  {age: time.Minute},
		"idle":                   {age: time.Hour, typed: IdleTimeout, want: Idle},
		"nearly idle":            {age: time.Hour, typed: IdleTimeout - 1},
		"too long":               {age: MaxDuration, want: TooLong},
		"silent":                 {age: time.Hour, seen: pongTimeout, want: ConnectionLost},
		"waits for a slow phone": {age: time.Hour, seen: pongTimeout, held: true},
	} {
		t.Run(name, func(t *testing.T) {
			s := &session{hub: hub, opened: now.Add(-tt.age)}
			s.typed.Store(now.Add(-tt.typed).UnixNano())
			for i := range s.ends {
				s.ends[i] = &end{pinged: now}
				s.ends[i].conn.Store(&websocket.Conn{})
				s.ends[i].seen.Store(now.UnixNano())
			}
			s.ends[Host].seen.Store(now.Add(-tt.seen).UnixNano())
			s.ends[Host].held.Store(tt.held)
			if got := s.overdue(now); got != tt.want {
				t.Errorf("overdue = %q, want %q", got, tt.want)
			}
		})
	}
}

func TestPingsKeepTheSessionAlive(t *testing.T) {
	e := newEnv(t)
	id, user, host := e.connected()
	listen(user)
	listen(host)
	for range 4 {
		e.advance(pingInterval, 1)
		time.Sleep(100 * time.Millisecond) // the answers arrive in real time
	}
	select {
	case got := <-e.ended:
		t.Fatalf("session %v ended: %+v", id, got)
	default:
	}
}

func TestSessionsPerUserAndServer(t *testing.T) {
	e := newEnv(t)
	server, user := uuid.New(), uuid.New()
	first := e.open(server, user)
	old := listen(e.dial(first, ""))
	second := e.open(server, user)
	wantLast(t, old, Replaced)
	e.wantEnded(first, Replaced)

	e.open(uuid.New(), user) // another server does not count
	e.open(server, uuid.New())
	e.open(server, uuid.New())
	if err := e.hub.Open(Info{ID: uuid.New(), ServerID: server, UserID: uuid.New()}); !errors.Is(err, ErrLimit) {
		t.Errorf("fourth session: %v", err)
	}
	third := e.open(server, user) // takes the place of the own one
	e.wantEnded(second, Replaced)
	if n := len(e.hub.Waiting(server)); n != 3 {
		t.Errorf("%d sessions wait, want 3", n)
	}
	e.dial(third, "?host")
	if n := len(e.hub.Waiting(server)); n != 2 {
		t.Errorf("%d sessions wait, want 2", n)
	}
	e.hub.CloseServer(server, ServerOffline)
	if n := len(e.hub.Waiting(server)); n != 0 {
		t.Errorf("%d sessions wait, want none", n)
	}
}

func TestAttachRefusals(t *testing.T) {
	e := newEnv(t)
	id, _, _ := e.connected()
	free := e.open(uuid.New(), uuid.New())
	for name, path := range map[string]string{
		"unknown": uuid.NewString(), "taken": id.String(), "taken by the program": id.String() + "?host", "of somebody else": free.String() + "?stranger",
	} {
		_, res, err := websocket.Dial(e.ctx(), e.url+path, nil) //nolint:bodyclose // not needed, see Dial
		if err == nil || res == nil || res.StatusCode != http.StatusNotFound {
			t.Errorf("%s: %v", name, err)
		}
	}
}

func TestCloseDoesNotWaitForClients(t *testing.T) {
	e := newEnv(t)
	id, _, _ := e.connected() // neither side reads, so neither answers the closing
	start := time.Now()
	e.hub.Close()
	if took := time.Since(start); took > time.Second {
		t.Errorf("Close took %v", took)
	}
	e.wantEnded(id, ConnectionLost)
	if err := e.hub.Open(Info{ID: uuid.New()}); err == nil {
		t.Error("a session was opened after the end")
	}
}
