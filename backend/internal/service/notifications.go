package service

import (
	"context"
	"fmt"
	"slices"
	"time"

	_ "time/tzdata" // the production image has no time zone files

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	defaultTimezone = "Europe/Istanbul"

	pushPending = "pending"
	pushSent    = "sent"
	pushFailed  = "failed"
	pushSkipped = "skipped"
)

// NotificationPreference says which alerts a user wants to hear about, and when their
// phone may ring.
type NotificationPreference struct {
	PushEnabled bool
	AlertKinds  []string
	// The quiet hours start at QuietStart and end before QuietEnd, on the clock of
	// Timezone. They may include midnight. Both are set or none.
	QuietStart, QuietEnd pgtype.Time
	Timezone             string
}

// defaultPreference applies to users who have not saved one.
func defaultPreference() NotificationPreference {
	return NotificationPreference{
		PushEnabled: true,
		AlertKinds: []string{
			string(AlertCPU), string(AlertMem), string(AlertDisk), string(AlertTemp), string(AlertAgentOffline), string(AlertServiceDown),
		},
		Timezone: defaultTimezone,
	}
}

// normalize checks p and brings the kinds into the order of the documents, each once.
func (p NotificationPreference) normalize() (NotificationPreference, error) {
	v := httpx.NewValidator()
	kinds := []string{}
	for _, kind := range defaultPreference().AlertKinds {
		if slices.Contains(p.AlertKinds, kind) {
			kinds = append(kinds, kind)
		}
	}
	for _, kind := range p.AlertKinds {
		if !slices.Contains(kinds, kind) {
			v.Add("alert_kinds", invalidValue)
		}
	}
	// LoadLocation takes these for UTC and for the zone of this machine.
	if _, err := time.LoadLocation(p.Timezone); err != nil || p.Timezone == "" || p.Timezone == "Local" {
		v.Add("timezone", invalidValue)
	}
	p.AlertKinds = kinds
	return p, v.Err()
}

// quiet reports whether now is in the quiet hours.
func (p NotificationPreference) quiet(now time.Time) bool {
	if !p.QuietStart.Valid || !p.QuietEnd.Valid {
		return false
	}
	zone, err := time.LoadLocation(p.Timezone)
	if err != nil {
		return false // rather ring than lose an alert
	}
	hour, minute, second := now.In(zone).Clock()
	at := (time.Duration(hour)*time.Hour + time.Duration(minute)*time.Minute + time.Duration(second)*time.Second).Microseconds()
	start, end := p.QuietStart.Microseconds, p.QuietEnd.Microseconds
	if start < end {
		return start <= at && at < end
	}
	return start <= at || at < end
}

// notifyMembers tells the members of a server about a new alert, in the transaction that
// opened it. Who does not want to hear about this kind gets nothing; who does not want a
// push, or not now, finds it in the app.
func notifyMembers(ctx context.Context, q *repository.Queries, rule repository.AlertRule, alertID uuid.UUID, title, body string, now time.Time) error {
	members, err := q.ListAlertRecipients(ctx, rule.ServerID)
	if err != nil {
		return fmt.Errorf("load alert recipients: %w", err)
	}
	for _, m := range members {
		preference := defaultPreference()
		if m.HasPreference {
			preference = NotificationPreference{
				PushEnabled: m.PushEnabled, AlertKinds: m.AlertKinds, QuietStart: m.QuietStart, QuietEnd: m.QuietEnd, Timezone: m.Timezone,
			}
		}
		if !slices.Contains(preference.AlertKinds, rule.Metric) {
			continue
		}
		status := pushPending
		if !preference.PushEnabled || preference.quiet(now) {
			status = pushSkipped
		}
		if err := q.CreateNotification(ctx, repository.CreateNotificationParams{
			UserID: m.UserID, AlertID: alertID, Title: title, Body: body, PushStatus: status, CreatedAt: now,
		}); err != nil {
			return fmt.Errorf("create notification: %w", err)
		}
	}
	return nil
}

// Notifications implements the notifications of a user, their preferences and the phones
// that receive pushes.
type Notifications struct {
	store *repository.Store
	clk   clock.Clock
	auth  *authz.Authorizer
}

// NewNotifications returns a Notifications service.
func NewNotifications(store *repository.Store, clk clock.Clock) *Notifications {
	return &Notifications{store: store, clk: clk, auth: authz.New(store)}
}

// List returns the user's notifications, newest first, and how many are unread. Those
// about a server that the user has left are not included.
func (n *Notifications) List(ctx context.Context, userID uuid.UUID, page httpx.PageParams) (list httpx.Page[repository.ListNotificationsRow], unread int64, err error) {
	servers, err := n.serversOf(ctx, userID)
	if err != nil {
		return list, 0, err
	}
	params := repository.ListNotificationsParams{UserID: userID, ServerIds: servers, MaxRows: int32(page.Limit) + 1}
	if page.Cursor != nil {
		params.CursorTime, params.CursorID = &page.Cursor.Time, &page.Cursor.ID
	}
	rows, err := n.store.ListNotifications(ctx, params)
	if err != nil {
		return list, 0, fmt.Errorf("load notifications: %w", err)
	}
	unread, err = n.store.CountUnreadNotifications(ctx, repository.CountUnreadNotificationsParams{UserID: userID, ServerIds: servers})
	if err != nil {
		return list, 0, fmt.Errorf("count unread notifications: %w", err)
	}
	list = firstPage(rows, page.Limit, func(r repository.ListNotificationsRow) (time.Time, uuid.UUID) { return r.CreatedAt, r.ID })
	return list, unread, nil
}

// MarkRead notes that the user has read a notification.
func (n *Notifications) MarkRead(ctx context.Context, userID, notificationID uuid.UUID) error {
	servers, err := n.serversOf(ctx, userID)
	if err != nil {
		return err
	}
	changed, err := n.store.MarkNotificationRead(ctx, repository.MarkNotificationReadParams{
		ID: notificationID, UserID: userID, ServerIds: servers, Now: n.clk.Now(),
	})
	if err != nil {
		return fmt.Errorf("mark notification as read: %w", err)
	}
	if changed == 0 {
		return apperr.ErrNotFound
	}
	return nil
}

// MarkAllRead notes that the user has read all their notifications.
func (n *Notifications) MarkAllRead(ctx context.Context, userID uuid.UUID) error {
	if err := n.store.MarkAllNotificationsRead(ctx, repository.MarkAllNotificationsReadParams{UserID: userID, Now: n.clk.Now()}); err != nil {
		return fmt.Errorf("mark notifications as read: %w", err)
	}
	return nil
}

func (n *Notifications) serversOf(ctx context.Context, userID uuid.UUID) ([]uuid.UUID, error) {
	members, err := n.auth.Memberships(ctx, userID)
	if err != nil {
		return nil, err
	}
	return serverIDs(members), nil
}

// ServerPreference is a preference that replaces the general one for a server.
type ServerPreference struct {
	ServerID   uuid.UUID
	ServerName string
	NotificationPreference
}

// Preferences returns the user's general preference and those for single servers.
func (n *Notifications) Preferences(ctx context.Context, userID uuid.UUID) (general NotificationPreference, perServer []ServerPreference, err error) {
	servers, err := n.serversOf(ctx, userID)
	if err != nil {
		return general, nil, err
	}
	rows, err := n.store.ListNotificationPreferences(ctx, repository.ListNotificationPreferencesParams{UserID: userID, ServerIds: servers})
	if err != nil {
		return general, nil, fmt.Errorf("load notification preferences: %w", err)
	}
	general = defaultPreference()
	for _, row := range rows {
		p := NotificationPreference{
			PushEnabled: row.PushEnabled, AlertKinds: row.AlertKinds, QuietStart: row.QuietStart, QuietEnd: row.QuietEnd, Timezone: row.Timezone,
		}
		if row.ServerID == nil {
			general = p
		} else {
			perServer = append(perServer, ServerPreference{ServerID: *row.ServerID, ServerName: row.ServerName.String, NotificationPreference: p})
		}
	}
	return general, perServer, nil
}

// SavePreference replaces the user's general preference and returns it as saved.
func (n *Notifications) SavePreference(ctx context.Context, userID uuid.UUID, p NotificationPreference) (NotificationPreference, error) {
	p, err := p.normalize()
	if err != nil {
		return NotificationPreference{}, err
	}
	return p, savePreference(ctx, n.store.Queries, userID, nil, p)
}

// SaveServerPreference replaces the user's preference for one server and returns it as
// saved.
func (n *Notifications) SaveServerPreference(ctx context.Context, actor Actor, serverID uuid.UUID, p NotificationPreference) (NotificationPreference, error) {
	// Under the lock on the server, so that nothing is left of a member who leaves.
	err := changeServer(ctx, n.store, actor, serverID, authz.ServerView, func(q *repository.Queries) error {
		var err error
		if p, err = p.normalize(); err != nil {
			return err
		}
		return savePreference(ctx, q, actor.UserID, &serverID, p)
	})
	return p, err
}

func savePreference(ctx context.Context, q *repository.Queries, userID uuid.UUID, serverID *uuid.UUID, p NotificationPreference) error {
	if err := q.SaveNotificationPreference(ctx, repository.SaveNotificationPreferenceParams{
		UserID: userID, ServerID: serverID, PushEnabled: p.PushEnabled, AlertKinds: p.AlertKinds,
		QuietStart: p.QuietStart, QuietEnd: p.QuietEnd, Timezone: p.Timezone,
	}); err != nil {
		return fmt.Errorf("save notification preference: %w", err)
	}
	return nil
}

// DeleteServerPreference makes the general preference apply to the server again.
func (n *Notifications) DeleteServerPreference(ctx context.Context, userID, serverID uuid.UUID) error {
	if err := n.auth.Can(ctx, userID, serverID, authz.ServerView, nil); err != nil {
		return err
	}
	if err := n.store.DeleteServerNotificationPreference(ctx, repository.DeleteServerNotificationPreferenceParams{UserID: userID, ServerID: serverID}); err != nil {
		return fmt.Errorf("delete notification preference: %w", err)
	}
	return nil
}

// SaveDevice sends the user's pushes to this phone, and no longer those of whoever used
// it before.
func (n *Notifications) SaveDevice(ctx context.Context, userID uuid.UUID, fcmToken, platform string) error {
	if err := n.store.SaveDeviceToken(ctx, repository.SaveDeviceTokenParams{
		UserID: userID, FcmToken: fcmToken, Platform: platform, Now: n.clk.Now(),
	}); err != nil {
		return fmt.Errorf("save device token: %w", err)
	}
	return nil
}
