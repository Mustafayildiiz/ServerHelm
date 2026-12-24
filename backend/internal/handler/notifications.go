package handler

import (
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

const (
	platformAndroid = "android"
	// maxDeviceToken is far more than Firebase uses, and still fits in an index.
	maxDeviceToken = 2048
)

func (a *API) notificationRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/notifications", Access: AccessVerified, Handler: a.listNotifications},
		{Method: http.MethodPost, Path: "/api/v1/notifications/{notification_id}/read", Access: AccessVerified, Handler: a.readNotification},
		{Method: http.MethodPost, Path: "/api/v1/notifications/read-all", Access: AccessVerified, Handler: a.readAllNotifications},
		{Method: http.MethodGet, Path: "/api/v1/me/notification-preferences", Access: AccessVerified, Handler: a.getPreferences},
		{Method: http.MethodPut, Path: "/api/v1/me/notification-preferences", Access: AccessVerified, Handler: a.savePreference},
		{Method: http.MethodPut, Path: "/api/v1/me/notification-preferences/servers/{server_id}", Access: AccessVerified, Handler: a.saveServerPreference},
		{Method: http.MethodDelete, Path: "/api/v1/me/notification-preferences/servers/{server_id}", Access: AccessVerified, Handler: a.deleteServerPreference},
		{Method: http.MethodPost, Path: "/api/v1/devices", Access: AccessVerified, Handler: a.saveDevice},
	}
}

type notificationResponse struct {
	ID        uuid.UUID  `json:"id"`
	AlertID   *uuid.UUID `json:"alert_id"`
	Title     string     `json:"title"`
	Body      string     `json:"body"`
	ReadAt    *time.Time `json:"read_at"`
	CreatedAt time.Time  `json:"created_at"`
}

func (a *API) listNotifications(w http.ResponseWriter, r *http.Request) {
	params, err := httpx.ParsePageParams(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	page, unread, err := a.notifications.List(r.Context(), principal(r).User.ID, params)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]notificationResponse, 0, len(page.Items))
	for _, n := range page.Items {
		items = append(items, notificationResponse{
			ID: n.ID, AlertID: n.AlertID, Title: n.Title, Body: n.Body, ReadAt: utcPtr(n.ReadAt), CreatedAt: n.CreatedAt.UTC(),
		})
	}
	httpx.JSON(w, http.StatusOK, struct {
		httpx.Page[notificationResponse]
		UnreadCount int64 `json:"unread_count"`
	}{httpx.NewPage(items, page.NextCursor), unread})
}

func (a *API) readNotification(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("notification_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.notifications.MarkRead(r.Context(), principal(r).User.ID, id); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) readAllNotifications(w http.ResponseWriter, r *http.Request) {
	if err := a.notifications.MarkAllRead(r.Context(), principal(r).User.ID); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

type preferenceResponse struct {
	PushEnabled bool     `json:"push_enabled"`
	AlertKinds  []string `json:"alert_kinds"`
	QuietStart  *string  `json:"quiet_start"`
	QuietEnd    *string  `json:"quiet_end"`
	Timezone    string   `json:"timezone"`
}

func newPreferenceResponse(p service.NotificationPreference) preferenceResponse {
	return preferenceResponse{
		PushEnabled: p.PushEnabled, AlertKinds: p.AlertKinds,
		QuietStart: clockText(p.QuietStart), QuietEnd: clockText(p.QuietEnd), Timezone: p.Timezone,
	}
}

type serverPreferenceResponse struct {
	ServerID   uuid.UUID `json:"server_id"`
	ServerName string    `json:"server_name"`
	preferenceResponse
}

// clockText writes a time of day as "23:00", and NULL as nil.
func clockText(t pgtype.Time) *string {
	if !t.Valid {
		return nil
	}
	minutes := t.Microseconds / time.Minute.Microseconds()
	return new(fmt.Sprintf("%02d:%02d", minutes/60, minutes%60))
}

// clockTime reads a time of day that the validator has accepted.
func clockTime(text *string) pgtype.Time {
	if text == nil {
		return pgtype.Time{}
	}
	t, err := time.Parse("15:04", *text)
	if err != nil {
		return pgtype.Time{}
	}
	return pgtype.Time{Microseconds: int64(t.Hour()*60+t.Minute()) * time.Minute.Microseconds(), Valid: true}
}

// decodePreference reads a whole preference. A missing field is an error, because it would
// silently turn something off.
func decodePreference(w http.ResponseWriter, r *http.Request) (service.NotificationPreference, error) {
	var req struct {
		PushEnabled *bool    `json:"push_enabled"`
		AlertKinds  []string `json:"alert_kinds"`
		QuietStart  *string  `json:"quiet_start"`
		QuietEnd    *string  `json:"quiet_end"`
		Timezone    string   `json:"timezone"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		return service.NotificationPreference{}, err
	}
	v := httpx.NewValidator()
	if req.PushEnabled == nil {
		v.Add("push_enabled", invalidValue)
	}
	if req.AlertKinds == nil {
		v.Add("alert_kinds", invalidValue)
	}
	v.QuietHours(req.QuietStart, req.QuietEnd)
	if err := v.Err(); err != nil {
		return service.NotificationPreference{}, err
	}
	return service.NotificationPreference{
		PushEnabled: *req.PushEnabled, AlertKinds: req.AlertKinds,
		QuietStart: clockTime(req.QuietStart), QuietEnd: clockTime(req.QuietEnd), Timezone: req.Timezone,
	}, nil
}

func (a *API) getPreferences(w http.ResponseWriter, r *http.Request) {
	general, servers, err := a.notifications.Preferences(r.Context(), principal(r).User.ID)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	perServer := make([]serverPreferenceResponse, 0, len(servers))
	for _, s := range servers {
		perServer = append(perServer, serverPreferenceResponse{
			ServerID: s.ServerID, ServerName: s.ServerName, preferenceResponse: newPreferenceResponse(s.NotificationPreference),
		})
	}
	httpx.JSON(w, http.StatusOK, struct {
		General preferenceResponse         `json:"general"`
		Servers []serverPreferenceResponse `json:"servers"`
	}{newPreferenceResponse(general), perServer})
}

func (a *API) savePreference(w http.ResponseWriter, r *http.Request) {
	preference, err := decodePreference(w, r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	saved, err := a.notifications.SavePreference(r.Context(), principal(r).User.ID, preference)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newPreferenceResponse(saved))
}

func (a *API) saveServerPreference(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("server_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	preference, err := decodePreference(w, r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	saved, err := a.notifications.SaveServerPreference(r.Context(), a.actor(r), id, preference)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newPreferenceResponse(saved))
}

func (a *API) deleteServerPreference(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("server_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.notifications.DeleteServerPreference(r.Context(), principal(r).User.ID, id); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) saveDevice(w http.ResponseWriter, r *http.Request) {
	var req struct {
		FCMToken string `json:"fcm_token"`
		Platform string `json:"platform"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	if req.FCMToken == "" || len(req.FCMToken) > maxDeviceToken || strings.ContainsRune(req.FCMToken, 0) {
		v.Add("fcm_token", invalidValue)
	}
	if req.Platform != platformAndroid {
		v.Add("platform", invalidValue)
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.notifications.SaveDevice(r.Context(), principal(r).User.ID, req.FCMToken, req.Platform); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}
