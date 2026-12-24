package service

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	auditAlertAcknowledged = "alert.acknowledged"
	auditAlertResolved     = "alert.resolved"
	auditTargetAlert       = "alert"
)

// AlertStatus is where an alert stands.
type AlertStatus string

// Alert states from docs/moduller/uyarilar-ve-bildirimler.md.
const (
	AlertOpen         AlertStatus = "open"
	AlertAcknowledged AlertStatus = "acknowledged"
	AlertResolved     AlertStatus = "resolved"
)

// Valid reports whether s is a known value.
func (s AlertStatus) Valid() bool {
	return s == AlertOpen || s == AlertAcknowledged || s == AlertResolved
}

// Alerts implements the alert rules, the engine that checks them, and the alerts it opens.
type Alerts struct {
	store        *repository.Store
	clk          clock.Clock
	auth         *authz.Authorizer
	audit        *Audit
	offlineAfter time.Duration
}

// NewAlerts returns an Alerts service. offlineAfter is how long a server may be silent
// until it counts as offline.
func NewAlerts(store *repository.Store, clk clock.Clock, offlineAfter time.Duration) (*Alerts, error) {
	if offlineAfter <= 0 {
		return nil, errors.New("OFFLINE_AFTER must be positive")
	}
	return &Alerts{store: store, clk: clk, auth: authz.New(store), audit: NewAudit(store, clk), offlineAfter: offlineAfter}, nil
}

// Alert is an alert as one member sees it.
type Alert struct {
	repository.ListAlertsRow
	CanAck bool
}

// AlertFilter narrows a list of alerts. Zero values do not filter.
type AlertFilter struct {
	ServerID *uuid.UUID
	Statuses []AlertStatus
}

// List returns the alerts of the user's servers, newest first.
func (a *Alerts) List(ctx context.Context, userID uuid.UUID, filter AlertFilter, page httpx.PageParams) (httpx.Page[Alert], error) {
	members, err := a.viewed(ctx, userID, filter.ServerID)
	if err != nil {
		return httpx.Page[Alert]{}, err
	}
	params := repository.ListAlertsParams{MaxRows: int32(page.Limit) + 1}
	for _, status := range filter.Statuses {
		params.Statuses = append(params.Statuses, string(status))
	}
	if page.Cursor != nil {
		params.CursorTime, params.CursorID = &page.Cursor.Time, &page.Cursor.ID
	}
	alerts, err := loadAlerts(ctx, a.store.Queries, members, params)
	if err != nil {
		return httpx.Page[Alert]{}, err
	}
	return firstPage(alerts, page.Limit, func(a Alert) (time.Time, uuid.UUID) { return a.OpenedAt, a.ID }), nil
}

// viewed returns the user's membership of one server, or of all their servers.
func (a *Alerts) viewed(ctx context.Context, userID uuid.UUID, serverID *uuid.UUID) ([]authz.Membership, error) {
	if serverID == nil {
		return a.auth.Memberships(ctx, userID)
	}
	if err := a.auth.Can(ctx, userID, *serverID, authz.ServerView, nil); err != nil {
		return nil, err
	}
	member, err := a.auth.Membership(ctx, userID, *serverID)
	return []authz.Membership{member}, err
}

// Get returns one alert.
func (a *Alerts) Get(ctx context.Context, userID, alertID uuid.UUID) (Alert, error) {
	serverID, err := a.serverOf(ctx, alertID)
	if err != nil {
		return Alert{}, err
	}
	if err := a.auth.Can(ctx, userID, serverID, authz.ServerView, nil); err != nil {
		return Alert{}, err
	}
	return getAlert(ctx, a.store.Queries, userID, serverID, alertID)
}

// Acknowledge notes that the actor has seen the alert. Doing it again changes nothing and
// leaves no audit record.
func (a *Alerts) Acknowledge(ctx context.Context, actor Actor, alertID uuid.UUID) (Alert, error) {
	return a.change(ctx, actor, alertID, func(q *repository.Queries, alert Alert) error {
		if AlertStatus(alert.Status) == AlertAcknowledged {
			return nil
		}
		if err := q.AcknowledgeAlert(ctx, repository.AcknowledgeAlertParams{ID: alertID, UserID: actor.UserID, Now: a.clk.Now()}); err != nil {
			return fmt.Errorf("acknowledge alert: %w", err)
		}
		return a.record(ctx, q, actor, alert, auditAlertAcknowledged)
	})
}

// Resolve closes the alert. If its condition still holds, no new one opens until it has
// ended once.
func (a *Alerts) Resolve(ctx context.Context, actor Actor, alertID uuid.UUID) (Alert, error) {
	return a.change(ctx, actor, alertID, func(q *repository.Queries, alert Alert) error {
		if err := q.ResolveAlert(ctx, repository.ResolveAlertParams{ID: alertID, UserID: actor.UserID, Now: a.clk.Now()}); err != nil {
			return fmt.Errorf("resolve alert: %w", err)
		}
		return a.record(ctx, q, actor, alert, auditAlertResolved)
	})
}

// change runs fn under the lock on the alert's server, for an actor who may handle its
// alerts, and returns the alert as fn left it. A resolved alert cannot change any more.
func (a *Alerts) change(ctx context.Context, actor Actor, alertID uuid.UUID, fn func(q *repository.Queries, alert Alert) error) (Alert, error) {
	serverID, err := a.serverOf(ctx, alertID)
	if err != nil {
		return Alert{}, err
	}
	var changed Alert
	err = changeServer(ctx, a.store, actor, serverID, authz.AlertAck, func(q *repository.Queries) error {
		alert, err := getAlert(ctx, q, actor.UserID, serverID, alertID)
		if err != nil {
			return err
		}
		if AlertStatus(alert.Status) == AlertResolved {
			return apperr.New(apperr.CodeAlertAlreadyResolved)
		}
		if err := fn(q, alert); err != nil {
			return err
		}
		changed, err = getAlert(ctx, q, actor.UserID, serverID, alertID)
		return err
	})
	return changed, err
}

func (a *Alerts) record(ctx context.Context, q *repository.Queries, actor Actor, alert Alert, action string) error {
	return a.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &alert.ServerID, Action: action,
		TargetType: auditTargetAlert, TargetID: &alert.ID, Metadata: map[string]any{"title": alert.Title},
	})
}

func (a *Alerts) serverOf(ctx context.Context, alertID uuid.UUID) (uuid.UUID, error) {
	serverID, err := a.store.GetAlertServer(ctx, alertID)
	if errors.Is(err, pgx.ErrNoRows) {
		return uuid.Nil, apperr.ErrNotFound
	}
	if err != nil {
		return uuid.Nil, fmt.Errorf("load server of alert: %w", err)
	}
	return serverID, nil
}

// getAlert loads one alert as userID sees it. It must follow a permission check.
func getAlert(ctx context.Context, q *repository.Queries, userID, serverID, alertID uuid.UUID) (Alert, error) {
	member, err := authz.New(q).Membership(ctx, userID, serverID)
	if err != nil {
		return Alert{}, err
	}
	alerts, err := loadAlerts(ctx, q, []authz.Membership{member}, repository.ListAlertsParams{ID: &alertID, MaxRows: 1})
	if err != nil {
		return Alert{}, err
	}
	if len(alerts) == 0 {
		return Alert{}, apperr.ErrNotFound
	}
	return alerts[0], nil
}

// loadAlerts loads alerts of the servers that the given memberships are for.
func loadAlerts(ctx context.Context, q *repository.Queries, members []authz.Membership, arg repository.ListAlertsParams) ([]Alert, error) {
	arg.ServerIds = serverIDs(members)
	rows, err := q.ListAlerts(ctx, arg)
	if err != nil {
		return nil, fmt.Errorf("load alerts: %w", err)
	}
	canAck := make(map[uuid.UUID]bool, len(members))
	for _, m := range members {
		canAck[m.ServerID] = slices.Contains(m.Capabilities(), authz.AlertAck)
	}
	out := make([]Alert, 0, len(rows))
	for _, row := range rows {
		out = append(out, Alert{ListAlertsRow: row, CanAck: canAck[row.ServerID]})
	}
	return out, nil
}

func serverIDs(members []authz.Membership) []uuid.UUID {
	ids := make([]uuid.UUID, 0, len(members))
	for _, m := range members {
		ids = append(ids, m.ServerID)
	}
	return ids
}
