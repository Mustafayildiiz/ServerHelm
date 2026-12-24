package service

import (
	"context"
	"errors"
	"fmt"
	"maps"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/push"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	// pushAttempts is how often a notification is tried.
	pushAttempts = 3
	// pushMaxAge is when a push is too old to be of use.
	pushMaxAge = time.Hour
	// pushSendTimeout bounds one try, to all devices of a user. A shutdown waits as long.
	pushSendTimeout = 10 * time.Second
	// pushSaveTimeout bounds each write to a notification.
	pushSaveTimeout = 5 * time.Second
)

// pushWait is the time from the start of a try to the next one. It is longer than a try
// can take, so there is never more than one at a time.
func pushWait(attempts int32) time.Duration {
	if attempts <= 1 {
		return 30 * time.Second
	}
	return 2 * time.Minute
}

// Pushes sends the notifications that wait for their push.
type Pushes struct {
	store  *repository.Store
	clk    clock.Clock
	sender push.Sender

	mu sync.Mutex
	// nextTry holds when a notification that has been tried may be tried again.
	nextTry map[uuid.UUID]time.Time
}

// NewPushes returns a Pushes service.
func NewPushes(store *repository.Store, clk clock.Clock, sender push.Sender) *Pushes {
	return &Pushes{store: store, clk: clk, sender: sender, nextTry: map[uuid.UUID]time.Time{}}
}

// SendPending sends every notification that is due, oldest first. When ctx ends it
// finishes the one it is at and leaves the others for later. Several runs may overlap,
// also in two processes: each try is made by one of them only.
func (p *Pushes) SendPending(ctx context.Context) error {
	if err := p.store.SkipOldPushes(ctx, p.clk.Now().Add(-pushMaxAge)); err != nil {
		return fmt.Errorf("skip old pushes: %w", err)
	}
	pending, err := p.store.ListPendingPushes(ctx, pushAttempts)
	if err != nil {
		return fmt.Errorf("list pending pushes: %w", err)
	}
	p.forgetOthers(pending)
	var failed []error
	for _, n := range pending {
		if ctx.Err() != nil {
			break
		}
		if !p.due(n) {
			continue
		}
		if err := p.try(context.WithoutCancel(ctx), n); err != nil {
			failed = append(failed, fmt.Errorf("notification %s: %w", n.ID, err))
		}
	}
	return errors.Join(failed...)
}

// due reports whether a notification may be tried now. One that somebody else has tried,
// like this backend before a restart, waits as if that had just happened.
func (p *Pushes) due(n repository.ListPendingPushesRow) bool {
	if n.PushAttempts == 0 {
		return true
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	now := p.clk.Now()
	next, known := p.nextTry[n.ID]
	if !known {
		next = now.Add(pushWait(n.PushAttempts))
		p.nextTry[n.ID] = next
	}
	return !now.Before(next)
}

// try sends one notification to all devices of its user. No transaction is open while
// it waits for the network.
func (p *Pushes) try(ctx context.Context, n repository.ListPendingPushesRow) error {
	started := p.clk.Now()
	claimCtx, cancelClaim := context.WithTimeout(ctx, pushSaveTimeout)
	defer cancelClaim()
	claimed, err := p.store.ClaimPush(claimCtx, repository.ClaimPushParams{ID: n.ID, Attempts: n.PushAttempts})
	if err != nil {
		return fmt.Errorf("claim: %w", err)
	}
	if claimed == 0 {
		return nil // somebody else is at it
	}
	attempt := n.PushAttempts + 1
	p.mu.Lock()
	p.nextTry[n.ID] = started.Add(pushWait(attempt))
	p.mu.Unlock()

	status, sendErr := p.send(ctx, n.ID)
	if status == pushPending && attempt >= pushAttempts {
		status = pushFailed
	}
	if status != pushPending {
		saveCtx, cancelSave := context.WithTimeout(ctx, pushSaveTimeout)
		defer cancelSave()
		if err := p.store.SetPushStatus(saveCtx, repository.SetPushStatusParams{ID: n.ID, PushStatus: status}); err != nil {
			sendErr = errors.Join(sendErr, fmt.Errorf("save result: %w", err))
		}
	}
	return sendErr
}

// send returns the status after one try: pending when it should be repeated.
func (p *Pushes) send(ctx context.Context, notificationID uuid.UUID) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, pushSendTimeout)
	defer cancel()
	devices, err := p.store.ListPushTargets(ctx, notificationID)
	if err != nil {
		return pushPending, fmt.Errorf("load devices: %w", err)
	}
	sent := false
	var failed []error
	for _, d := range devices {
		err := p.sender.Send(ctx, d.FcmToken, push.Message{Title: d.Title, Body: d.Body, AlertID: d.AlertID, ServerID: d.ServerID})
		switch {
		case err == nil:
			sent = true
		case errors.Is(err, push.ErrUnregistered):
			if err := p.store.DeleteDeviceToken(ctx, d.FcmToken); err != nil {
				failed = append(failed, fmt.Errorf("delete dead device token: %w", err))
			}
		default:
			failed = append(failed, fmt.Errorf("send: %w", err))
		}
	}
	switch {
	case sent:
		return pushSent, errors.Join(failed...)
	case len(failed) > 0:
		return pushPending, errors.Join(failed...)
	default:
		return pushSkipped, nil // no device is left
	}
}

// forgetOthers drops what is known about notifications that are not pending any more.
func (p *Pushes) forgetOthers(pending []repository.ListPendingPushesRow) {
	keep := make(map[uuid.UUID]bool, len(pending))
	for _, n := range pending {
		keep[n.ID] = true
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	maps.DeleteFunc(p.nextTry, func(id uuid.UUID, _ time.Time) bool { return !keep[id] })
}
