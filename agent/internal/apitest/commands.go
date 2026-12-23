package apitest

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"time"
)

// Command is a command for the agent.
type Command struct {
	ID        string
	Action    string
	Ref       string
	Lines     int // left out of args when zero
	ExpiresAt time.Time
}

// Result is a command result that the backend accepted.
type Result struct {
	Token string
	ID    string
	Body  map[string]any
}

// commands is the part of the backend that follows the state machine of
// docs/03-mimari.md.
type commands struct {
	queue  []Command
	queued chan struct{} // closed when something is added to queue
	polls  int           // number of polls so far
	states map[string]string

	// One of these is closed: idle while a poll is held open because there is
	// nothing to deliver, busy otherwise.
	idle, busy chan struct{}
}

func newCommands() commands {
	busy := make(chan struct{})
	close(busy)
	return commands{
		queued: make(chan struct{}),
		states: make(map[string]string),
		idle:   make(chan struct{}),
		busy:   busy,
	}
}

func (c *commands) setIdle(idle bool) {
	now, other := &c.busy, &c.idle
	if idle {
		now, other = other, now
	}
	select {
	case <-*now: // no change
	default:
		close(*now)
		*other = make(chan struct{})
	}
}

// Queue hands over commands with the current or the next poll. A command that
// was queued before is delivered again, which a real backend never does.
func (b *Backend) Queue(commands ...Command) {
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, c := range commands {
		if b.commands.states[c.ID] == "" {
			b.commands.states[c.ID] = "queued"
		}
		b.commands.queue = append(b.commands.queue, c)
	}
	b.commands.setIdle(false)
	close(b.commands.queued)
	b.commands.queued = make(chan struct{})
}

// CommandState returns the state of a command.
func (b *Backend) CommandState(id string) string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.commands.states[id]
}

// TimeOut ends every unfinished command, as the backend does when it expires or
// when no result arrives.
func (b *Backend) TimeOut() {
	b.mu.Lock()
	defer b.mu.Unlock()
	for id, state := range b.commands.states {
		if state == "queued" || state == "sent" || state == "acked" {
			b.commands.states[id] = "timeout"
		}
	}
}

// Idle returns a channel that is closed as soon as the agent asks for commands
// and there are none.
func (b *Backend) Idle() <-chan struct{} {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.commands.idle
}

// WaitUntilIdle waits until the agent asks for commands and there are none.
func (b *Backend) WaitUntilIdle() {
	b.t.Helper()
	receive(b.t, b.Idle(), "the agent to be idle")
}

// WaitUntilGone waits until the backend has noticed that the agent does not ask
// for commands any more. A command that is queued earlier could get lost.
func (b *Backend) WaitUntilGone() {
	b.t.Helper()
	b.mu.Lock()
	busy := b.commands.busy
	b.mu.Unlock()
	receive(b.t, busy, "the last poll to end")
}

// NextResult waits for the next accepted command result.
func (b *Backend) NextResult() Result {
	b.t.Helper()
	return receive(b.t, b.Results, "a command result")
}

// Fault replaces the answer to one request. next is the normal handler.
type Fault func(w http.ResponseWriter, r *http.Request, next http.Handler)

type fault struct {
	suffix string
	fault  Fault
}

// Fail applies each fault to one request whose path ends with suffix, in the
// given order.
func (b *Backend) Fail(suffix string, faults ...Fault) {
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, f := range faults {
		b.faults = append(b.faults, fault{suffix, f})
	}
}

// takeFault needs b.mu.
func (b *Backend) takeFault(path string) Fault {
	for i, f := range b.faults {
		if strings.HasSuffix(path, f.suffix) {
			b.faults = append(b.faults[:i:i], b.faults[i+1:]...)
			return f.fault
		}
	}
	return nil
}

// Unavailable is an error of a proxy; the request does not arrive.
func Unavailable(w http.ResponseWriter, _ *http.Request, _ http.Handler) {
	w.WriteHeader(http.StatusBadGateway)
}

// LostRequest breaks the connection before the request is processed.
func LostRequest(http.ResponseWriter, *http.Request, http.Handler) {
	panic(http.ErrAbortHandler)
}

// LostAnswer processes the request and then breaks the connection.
func LostAnswer(_ http.ResponseWriter, r *http.Request, next http.Handler) {
	next.ServeHTTP(httptest.NewRecorder(), r)
	panic(http.ErrAbortHandler)
}

func (b *Backend) pollCommands(w http.ResponseWriter, r *http.Request) {
	if _, ok := b.Authenticate(w, r); !ok {
		return
	}
	b.mu.Lock()
	b.commands.polls++
	poll, down := b.commands.polls, b.down
	b.mu.Unlock()
	for {
		b.mu.Lock()
		if poll != b.commands.polls {
			// Left over from a connection that is gone. It must not swallow what
			// the current poll waits for.
			b.mu.Unlock()
			return
		}
		batch, queued := b.commands.queue, b.commands.queued
		batch = batch[:min(len(batch), 10)]
		b.commands.queue = b.commands.queue[len(batch):]
		for _, c := range batch {
			if b.commands.states[c.ID] == "queued" {
				b.commands.states[c.ID] = "sent"
			}
		}
		b.commands.setIdle(len(batch) == 0)
		b.mu.Unlock()

		if len(batch) > 0 {
			WriteJSON(w, http.StatusOK, commandsJSON(batch))
			return
		}
		select {
		case <-queued:
			continue
		case <-r.Context().Done():
		case <-down:
		}
		b.mu.Lock()
		if poll == b.commands.polls {
			b.commands.setIdle(false)
		}
		b.mu.Unlock()
		panic(http.ErrAbortHandler) // no answer
	}
}

func commandsJSON(batch []Command) string {
	items := []any{}
	for _, c := range batch {
		args := map[string]any{}
		if c.Lines != 0 {
			args["lines"] = c.Lines
		}
		items = append(items, map[string]any{
			"id": c.ID, "action": c.Action, "external_ref": c.Ref, "args": args,
			"expires_at": c.ExpiresAt.UTC().Format(time.RFC3339Nano),
		})
	}
	body, err := json.Marshal(map[string]any{"commands": items})
	if err != nil {
		panic(err)
	}
	return string(body)
}

func (b *Backend) ackCommand(w http.ResponseWriter, r *http.Request) {
	if _, ok := b.Authenticate(w, r); !ok {
		return
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	id := r.PathValue("id")
	switch b.commands.states[id] {
	case "sent":
		b.commands.states[id] = "acked"
		w.WriteHeader(http.StatusNoContent)
	case "acked":
		w.WriteHeader(http.StatusNoContent)
	case "", "queued":
		WriteError(w, http.StatusNotFound, "not_found", "Bulunamadı.")
	default:
		WriteError(w, http.StatusConflict, "command_finished", "Komut zaten sonuçlandı.")
	}
}

func (b *Backend) commandResult(w http.ResponseWriter, r *http.Request) {
	token, ok := b.Authenticate(w, r)
	if !ok {
		return
	}
	var body map[string]any
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		WriteError(w, http.StatusBadRequest, "bad_request", "İstek anlaşılamadı.")
		return
	}
	outcome, _ := body["outcome"].(string)

	b.mu.Lock()
	defer b.mu.Unlock()
	id := r.PathValue("id")
	switch state := b.commands.states[id]; {
	case state == "" || state == "queued":
		WriteError(w, http.StatusNotFound, "not_found", "Bulunamadı.")
	case state == "sent" && outcome == "rejected",
		state == "acked" && (outcome == "succeeded" || outcome == "failed"):
		b.commands.states[id] = outcome
		b.Results <- Result{Token: token, ID: id, Body: body}
		w.WriteHeader(http.StatusNoContent)
	case state == "sent" || state == "acked":
		b.t.Errorf("command %s: result %q is not allowed in the state %s", id, outcome, state)
		WriteError(w, http.StatusUnprocessableEntity, "validation_failed", "Bazı alanlar geçersiz.")
	default:
		WriteError(w, http.StatusConflict, "command_finished", "Komut zaten sonuçlandı.")
	}
}
