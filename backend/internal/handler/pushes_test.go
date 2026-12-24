package handler_test

import (
	"context"
	"errors"
	"reflect"
	"slices"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/push"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

// delivery is a push that reached a phone.
type delivery struct {
	Device string
	push.Message
}

// phones receives pushes instead of Firebase.
type phones struct {
	mu       sync.Mutex
	received []delivery
	tries    []string         // devices, also of failed pushes
	fail     map[string]error // by device
	// during runs while the push is on its way.
	during func(ctx context.Context)
}

func (p *phones) Send(ctx context.Context, device string, msg push.Message) error {
	p.mu.Lock()
	during, err := p.during, p.fail[device]
	p.tries = append(p.tries, device)
	p.mu.Unlock()
	if during != nil {
		during(ctx)
	}
	if err != nil {
		return err
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	p.received = append(p.received, delivery{device, msg})
	return nil
}

var errNoConnection = errors.New("no connection")

// tried returns the devices of all tries since the last call.
func (p *phones) tried() []string {
	p.mu.Lock()
	defer p.mu.Unlock()
	tries := p.tries
	p.tries = nil
	return tries
}

func (e *env) device(userID, token string) {
	e.t.Helper()
	e.exec(`INSERT INTO device_tokens (user_id, fcm_token, platform) VALUES ($1, $2, 'android')`, userID, token)
}

func (e *env) sendPushes() {
	e.t.Helper()
	if err := e.pushes.SendPending(context.Background()); err != nil {
		e.t.Fatal(err)
	}
}

// wantPush checks where the push of a notification stands.
func (e *env) wantPush(notificationID, status string, attempts int) {
	e.t.Helper()
	var got string
	e.query(&got, `SELECT push_status FROM notifications WHERE id = $1`, notificationID)
	if n := e.count(`SELECT push_attempts FROM notifications WHERE id = $1`, notificationID); got != status || n != attempts {
		e.t.Fatalf("push is %s after %d tries, want %s after %d", got, n, status, attempts)
	}
}

// pushEnv is a server with an open alert, for the pushes about it.
func pushEnv(t *testing.T) (e *env, owner session, server, alert string) {
	t.Helper()
	e = newEnv(t)
	owner = e.registerVerified("a@serverhelm.test")
	server = e.createServer(owner, "Ev Sunucusu")
	return e, owner, server, e.alert(server, "open")
}

// TestPushFromAlert follows an alert from its cause to the phones.
func TestPushFromAlert(t *testing.T) {
	t.Parallel()
	w := newWatched(t)
	viewer := w.registerVerified("b@serverhelm.test")
	w.addMember(w.id, viewer, "viewer")
	w.device(w.owner.userID, "phone")
	w.device(w.owner.userID, "tablet")
	w.device(viewer.userID, "viewer-phone")
	w.sync(w.key, reported("minecraft", "running")).want(204)
	w.sync(w.key, reported("minecraft", "stopped")).want(204)
	w.after(10 * time.Second)
	w.sendPushes()
	w.sendPushes()

	var alert string
	w.query(&alert, `SELECT id::text FROM alerts`)
	msg := push.Message{Title: "minecraft durdu", Body: "Ev Sunucusu · beklenmedik şekilde durdu", AlertID: uuid.MustParse(alert), ServerID: uuid.MustParse(w.id)}
	slices.SortFunc(w.phones.received, func(a, b delivery) int { return slices.Compare([]byte(a.Device), []byte(b.Device)) })
	if want := []delivery{{"phone", msg}, {"tablet", msg}, {"viewer-phone", msg}}; !reflect.DeepEqual(w.phones.received, want) {
		t.Errorf("pushes =\n%v, want\n%v", w.phones.received, want)
	}
	if n := w.count(`SELECT count(*) FROM notifications WHERE push_status = 'sent' AND push_attempts = 1`); n != 2 {
		t.Errorf("%d notifications are sent, want 2", n)
	}
}

func TestPushOutcomes(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		devices map[string]error
		status  string
		left    int  // devices
		reports bool // an error for the log
	}{
		"no device":                 {nil, "skipped", 0, false},
		"one device":                {map[string]error{"a": nil}, "sent", 1, false},
		"one of two works":          {map[string]error{"a": errNoConnection, "b": nil}, "sent", 2, true},
		"dead and working":          {map[string]error{"a": push.ErrUnregistered, "b": nil}, "sent", 1, false},
		"only dead ones":            {map[string]error{"a": push.ErrUnregistered, "b": push.ErrUnregistered}, "skipped", 0, false},
		"dead and out of reach":     {map[string]error{"a": push.ErrUnregistered, "b": errNoConnection}, "pending", 1, true},
		"nobody can be reached now": {map[string]error{"a": errNoConnection}, "pending", 1, true},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			e, owner, _, alert := pushEnv(t)
			for device, err := range c.devices {
				e.device(owner.userID, device)
				if err != nil {
					e.phones.fail[device] = err
				}
			}
			id := e.notification(owner.userID, alert, "CPU %92")
			err := e.pushes.SendPending(context.Background())
			if (err != nil) != c.reports {
				t.Errorf("err = %v, want one: %v", err, c.reports)
			}
			e.wantPush(id, c.status, 1)
			if n := e.count(`SELECT count(*) FROM device_tokens`); n != c.left {
				t.Errorf("%d devices are left, want %d", n, c.left)
			}
			if tries := e.phones.tried(); len(tries) != len(c.devices) {
				t.Errorf("tried %v", tries)
			}
		})
	}
}

func TestPushRetries(t *testing.T) {
	t.Parallel()
	e, owner, _, alert := pushEnv(t)
	e.device(owner.userID, "phone")
	e.phones.fail["phone"] = errNoConnection
	id := e.notification(owner.userID, alert, "CPU %92")
	try := func(want int) {
		t.Helper()
		err := e.pushes.SendPending(context.Background())
		if tries := len(e.phones.tried()); tries != want || (err != nil) != (want > 0) {
			t.Fatalf("%d tries, err = %v; want %d", tries, err, want)
		}
	}
	try(1)
	e.clk.Advance(29 * time.Second)
	try(0)
	e.clk.Advance(time.Second)
	try(1)
	e.wantPush(id, "pending", 2)
	e.clk.Advance(119 * time.Second) // longer than the first time
	try(0)
	e.clk.Advance(time.Second)
	try(1)
	e.wantPush(id, "failed", 3)
	e.clk.Advance(time.Hour)
	try(0)
	e.wantPush(id, "failed", 3)

	// A try that works ends it.
	id = e.notification(owner.userID, alert, "CPU %93")
	try(1)
	delete(e.phones.fail, "phone")
	e.clk.Advance(30 * time.Second)
	e.sendPushes()
	e.wantPush(id, "sent", 2)
}

func TestPushesThatAreNotSent(t *testing.T) {
	t.Parallel()
	e, owner, server, alert := pushEnv(t)
	other := e.createServer(owner, "Ofis")
	gone := e.alert(other, "open")
	members := map[string]string{}
	for _, name := range []string{"left", "disabled", "deleted server"} {
		members[name] = e.newMember(server, "viewer")
		e.device(members[name], name)
	}
	e.addMember(other, session{userID: members["deleted server"]}, "viewer")
	e.device(owner.userID, "phone")

	old := e.notification(owner.userID, alert, "old")
	e.clk.Advance(time.Second)
	hour := e.notification(owner.userID, alert, "an hour")
	e.clk.Advance(time.Hour)
	left := e.notification(members["left"], alert, "left")
	disabled := e.notification(members["disabled"], alert, "disabled")
	deleted := e.notification(members["deleted server"], gone, "deleted server")
	quiet := e.notification(owner.userID, alert, "quiet")
	e.exec(`UPDATE notifications SET push_status = 'skipped' WHERE id = $1`, quiet)
	e.exec(`DELETE FROM server_members WHERE server_id = $1 AND user_id = $2`, server, members["left"])
	e.exec(`UPDATE users SET status = 'disabled' WHERE id = $1`, members["disabled"])
	e.exec(`DELETE FROM servers WHERE id = $1`, other)

	e.sendPushes()
	if len(e.phones.received) != 1 || e.phones.received[0].Title != "an hour" || len(e.phones.tried()) != 1 {
		t.Errorf("pushes = %v, want only the one that is an hour old", e.phones.received)
	}
	e.wantPush(hour, "sent", 1)
	e.wantPush(old, "skipped", 0)
	e.wantPush(quiet, "skipped", 0)
	for _, id := range []string{left, disabled, deleted} {
		e.wantPush(id, "skipped", 1)
	}
}

// TestOverlappingPushRuns starts other runs while a push is on its way: in the same
// backend and in a second one, as during an update.
func TestOverlappingPushRuns(t *testing.T) {
	t.Parallel()
	e, owner, _, alert := pushEnv(t)
	e.device(owner.userID, "phone")
	first := e.notification(owner.userID, alert, "1")
	e.clk.Advance(time.Second)
	second := e.notification(owner.userID, alert, "2")
	another := service.NewPushes(repository.NewStore(e.pool), e.clk, e.phones)
	e.phones.during = func(context.Context) {
		if n := e.pool.Stat().AcquiredConns(); n != 0 {
			t.Errorf("%d database connections are in use during a push", n)
		}
		e.phones.mu.Lock()
		e.phones.during = nil
		e.phones.mu.Unlock()
		e.sendPushes()
		if err := another.SendPending(context.Background()); err != nil {
			t.Error(err)
		}
	}
	e.sendPushes()
	if n := len(e.phones.tried()); n != 2 {
		t.Errorf("%d pushes for 2 notifications", n)
	}
	e.wantPush(first, "sent", 1)
	e.wantPush(second, "sent", 1)
}

// TestPushRace lets two runs read the same waiting notification before either starts it.
func TestPushRace(t *testing.T) {
	t.Parallel()
	e, owner, _, alert := pushEnv(t)
	e.device(owner.userID, "phone")
	id := e.notification(owner.userID, alert, "1")
	another := service.NewPushes(repository.NewStore(e.pool), e.clk, e.phones)
	run := func(p *service.Pushes) func() response {
		return func() response {
			if err := p.SendPending(context.Background()); err != nil {
				t.Error(err)
			}
			return response{t: t}
		}
	}
	e.raceBehind(`WITH n AS (SELECT id FROM notifications WHERE id = $1 FOR UPDATE) SELECT pg_backend_pid() FROM n`, list(id), run(e.pushes), run(another))
	if n := len(e.phones.tried()); n != 1 {
		t.Errorf("sent %d times", n)
	}
	e.wantPush(id, "sent", 1)
}

func TestPushAfterRestart(t *testing.T) {
	t.Parallel()
	e, owner, _, alert := pushEnv(t)
	e.device(owner.userID, "phone")
	id := e.notification(owner.userID, alert, "1")
	// The backend died during the first try. The new one cannot know whether it still runs.
	e.exec(`UPDATE notifications SET push_attempts = 1`)
	e.sendPushes()
	e.clk.Advance(29 * time.Second)
	e.sendPushes()
	e.wantPush(id, "pending", 1)
	e.clk.Advance(time.Second)
	e.sendPushes()
	e.wantPush(id, "sent", 2)

	// After the last try nothing is left but to give up when it is too old.
	id = e.notification(owner.userID, alert, "2")
	e.exec(`UPDATE notifications SET push_attempts = 3 WHERE id = $1`, id)
	e.clk.Advance(time.Hour)
	e.sendPushes()
	e.wantPush(id, "pending", 3)
	e.clk.Advance(time.Second)
	e.sendPushes()
	e.wantPush(id, "skipped", 3)
}

func TestPushShutdown(t *testing.T) {
	t.Parallel()
	e, owner, _, alert := pushEnv(t)
	e.device(owner.userID, "phone")
	first := e.notification(owner.userID, alert, "1")
	e.clk.Advance(time.Second)
	second := e.notification(owner.userID, alert, "2")
	ctx, stop := context.WithCancel(context.Background())
	defer stop()
	e.phones.during = func(sending context.Context) {
		stop()
		if err := sending.Err(); err != nil {
			t.Errorf("the push was cut off: %v", err)
		}
		if deadline, ok := sending.Deadline(); !ok || time.Until(deadline) > 10*time.Second {
			t.Error("a shutdown could wait for ever")
		}
	}
	if err := e.pushes.SendPending(ctx); err != nil {
		t.Fatal(err)
	}
	e.wantPush(first, "sent", 1)
	e.wantPush(second, "pending", 0)
	e.phones.during = nil
	e.sendPushes()
	e.wantPush(second, "sent", 1)
}
