package remote

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

// fakeShell gives back what it gets until it is closed.
type fakeShell struct {
	cols, rows int
	r          *io.PipeReader
	w          *io.PipeWriter
	sizes      chan [2]int
	closed     chan struct{}
	once       sync.Once
}

func newFakeShell(cols, rows int) *fakeShell {
	r, w := io.Pipe()
	return &fakeShell{cols: cols, rows: rows, r: r, w: w, sizes: make(chan [2]int, 8), closed: make(chan struct{})}
}

func (s *fakeShell) Read(p []byte) (int, error)  { return s.r.Read(p) }
func (s *fakeShell) Write(p []byte) (int, error) { return s.w.Write(p) }
func (s *fakeShell) Resize(cols, rows int) error { s.sizes <- [2]int{cols, rows}; return nil }
func (s *fakeShell) Close()                      { s.once.Do(func() { close(s.closed); _ = s.w.Close() }) }

type env struct {
	t      *testing.T
	ctx    context.Context
	stop   context.CancelFunc
	done   chan struct{}
	conns  chan *websocket.Conn
	shells chan *fakeShell
	logs   *syncBuffer
}

type syncBuffer struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (b *syncBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.b.Write(p)
}

func (b *syncBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.b.String()
}

// start runs a Runner against a backend that announces one session until it is joined.
func start(t *testing.T, openErr error) *env {
	t.Helper()
	e := &env{t: t, done: make(chan struct{}), conns: make(chan *websocket.Conn, 1), shells: make(chan *fakeShell, 1), logs: &syncBuffer{}}
	e.ctx, e.stop = context.WithTimeout(context.Background(), 20*time.Second)
	joined := make(chan struct{})
	mux := http.NewServeMux()
	mux.HandleFunc("GET /agent/v1/terminal/poll", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer shtrm_key" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		select {
		case <-joined:
			<-r.Context().Done()
		default:
			_, _ = w.Write([]byte(`{"sessions":[{"id":"s1"}]}`))
		}
	})
	var once sync.Once
	mux.HandleFunc("GET /agent/v1/terminal/s1/stream", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer shtrm_key" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		c, err := websocket.Accept(w, r, nil)
		if err != nil {
			t.Error(err)
			return
		}
		once.Do(func() { close(joined) })
		e.conns <- c
		<-e.ctx.Done()
	})
	srv := httptest.NewServer(mux)
	client, err := api.New(strings.Replace(srv.URL, "127.0.0.1", "localhost", 1), "test")
	if err != nil {
		t.Fatal(err)
	}
	runner := Runner{
		Client: client, Key: "shtrm_key", Clock: clock.System{}, Logger: slog.New(slog.NewTextHandler(e.logs, nil)),
		Open: func(cols, rows int) (Shell, error) {
			if openErr != nil {
				return nil, openErr
			}
			s := newFakeShell(cols, rows)
			e.shells <- s
			return s, nil
		},
	}
	go func() { defer close(e.done); runner.Run(e.ctx) }()
	t.Cleanup(func() { e.stop(); <-e.done; srv.Close() })
	return e
}

func wait[T any](e *env, c <-chan T) T {
	e.t.Helper()
	select {
	case v := <-c:
		return v
	case <-e.ctx.Done():
		e.t.Fatal("nothing happened in time")
		panic("unreachable")
	}
}

func (e *env) send(c *websocket.Conn, kind websocket.MessageType, data string) {
	e.t.Helper()
	if err := c.Write(e.ctx, kind, []byte(data)); err != nil {
		e.t.Fatal(err)
	}
}

func (e *env) connected() (*websocket.Conn, *fakeShell) {
	e.t.Helper()
	c := wait(e, e.conns)
	e.send(c, websocket.MessageText, `{"type":"resize","cols":80,"rows":24}`)
	if _, data, err := c.Read(e.ctx); err != nil || !json.Valid(data) || string(data) != `{"type":"ready"}` {
		e.t.Fatalf("first message = %q, %v", data, err)
	}
	return c, wait(e, e.shells)
}

func TestSession(t *testing.T) {
	t.Parallel()
	e := start(t, nil)
	c, shell := e.connected()
	if shell.cols != 80 || shell.rows != 24 {
		t.Errorf("size = %d×%d", shell.cols, shell.rows)
	}
	typed := "parola\xff\x00ş"
	e.send(c, websocket.MessageBinary, typed)
	if kind, data, err := c.Read(e.ctx); err != nil || kind != websocket.MessageBinary || string(data) != typed {
		t.Errorf("output = %q, %v", data, err)
	}
	for _, bad := range []string{`{`, `{"type":"resize","cols":1,"rows":24}`, `{"type":"resize","cols":80,"rows":501}`, `{"type":"other"}`} {
		e.send(c, websocket.MessageText, bad)
	}
	e.send(c, websocket.MessageText, `{"type":"resize","cols":100,"rows":30}`)
	if got := wait(e, shell.sizes); got != [2]int{100, 30} {
		t.Errorf("new size = %v", got)
	}

	shell.Close() // "exit" in the shell
	if _, _, err := c.Read(e.ctx); websocket.CloseStatus(err) != websocket.StatusNormalClosure {
		t.Errorf("end = %v, want a normal closure", err)
	}
	if strings.Contains(e.logs.String(), "parola") {
		t.Error("the log holds what was typed")
	}
}

func TestUserLeaves(t *testing.T) {
	t.Parallel()
	e := start(t, nil)
	c, shell := e.connected()
	_ = c.CloseNow()
	wait(e, shell.closed)
}

func TestProgramStops(t *testing.T) {
	t.Parallel()
	e := start(t, nil)
	_, shell := e.connected()
	e.stop()
	<-e.done // waits for the shells
	select {
	case <-shell.closed:
	default:
		t.Error("the shell is still open")
	}
}

func TestShellDoesNotStart(t *testing.T) {
	t.Parallel()
	e := start(t, errors.New("no shell"))
	c := wait(e, e.conns)
	e.send(c, websocket.MessageText, `{"type":"resize","cols":80,"rows":24}`)
	if _, _, err := c.Read(e.ctx); websocket.CloseStatus(err) != websocket.StatusInternalError {
		t.Errorf("end = %v, want an internal error", err)
	}
}
