package handler

import (
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

func (a *API) alertRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/alert-rules", Access: AccessVerified, Handler: a.listAlertRules},
		{Method: http.MethodPost, Path: "/api/v1/servers/{id}/alert-rules", Access: AccessVerified, Handler: a.createAlertRule},
		{Method: http.MethodPatch, Path: "/api/v1/alert-rules/{rule_id}", Access: AccessVerified, Handler: a.updateAlertRule},
		{Method: http.MethodDelete, Path: "/api/v1/alert-rules/{rule_id}", Access: AccessVerified, Handler: a.deleteAlertRule},
		{Method: http.MethodGet, Path: "/api/v1/alerts", Access: AccessVerified, Handler: a.listAlerts},
		{Method: http.MethodGet, Path: "/api/v1/alerts/{alert_id}", Access: AccessVerified, Handler: a.getAlert},
		{Method: http.MethodPost, Path: "/api/v1/alerts/{alert_id}/ack", Access: AccessVerified, Handler: a.acknowledgeAlert},
		{Method: http.MethodPost, Path: "/api/v1/alerts/{alert_id}/resolve", Access: AccessVerified, Handler: a.resolveAlert},
	}
}

type alertRuleResponse struct {
	ID        uuid.UUID  `json:"id"`
	ServerID  uuid.UUID  `json:"server_id"`
	ServiceID *uuid.UUID `json:"service_id"`
	Metric    string     `json:"metric"`
	Operator  *string    `json:"operator"`
	Threshold *float32   `json:"threshold"`
	DurationS int32      `json:"duration_s"`
	Severity  string     `json:"severity"`
	Enabled   bool       `json:"enabled"`
}

func newAlertRuleResponse(r repository.AlertRule) alertRuleResponse {
	return alertRuleResponse{
		ID:        r.ID,
		ServerID:  r.ServerID,
		ServiceID: r.ServiceID,
		Metric:    r.Metric,
		Operator:  textPtr(r.Operator),
		Threshold: floatPtr(r.Threshold),
		DurationS: r.DurationS,
		Severity:  r.Severity,
		Enabled:   r.Enabled,
	}
}

// floatPtr returns nil for NULL. See metricsResponse for the type.
func floatPtr(f pgtype.Float4) *float32 {
	if !f.Valid {
		return nil
	}
	return &f.Float32
}

type alertResponse struct {
	ID             uuid.UUID  `json:"id"`
	ServerID       uuid.UUID  `json:"server_id"`
	ServerName     string     `json:"server_name"`
	ServiceID      *uuid.UUID `json:"service_id"`
	ServiceName    *string    `json:"service_name"`
	RuleID         *uuid.UUID `json:"rule_id"`
	Metric         string     `json:"metric"`
	Severity       string     `json:"severity"`
	Threshold      *float32   `json:"threshold"`
	Value          *float32   `json:"value"`
	Title          string     `json:"title"`
	Status         string     `json:"status"`
	OpenedAt       time.Time  `json:"opened_at"`
	AcknowledgedBy *userRef   `json:"acknowledged_by"`
	AcknowledgedAt *time.Time `json:"acknowledged_at"`
	ResolvedBy     *userRef   `json:"resolved_by"`
	ResolvedAt     *time.Time `json:"resolved_at"`
	CanAck         bool       `json:"can_ack"`
}

func newAlertResponse(a service.Alert) alertResponse {
	return alertResponse{
		ID:             a.ID,
		ServerID:       a.ServerID,
		ServerName:     a.ServerName,
		ServiceID:      a.ServiceID,
		ServiceName:    textPtr(a.ServiceName),
		RuleID:         a.RuleID,
		Metric:         a.Metric,
		Severity:       a.Severity,
		Threshold:      floatPtr(a.Threshold),
		Value:          floatPtr(a.Value),
		Title:          a.Title,
		Status:         a.Status,
		OpenedAt:       a.OpenedAt.UTC(),
		AcknowledgedBy: optionalUser(a.AcknowledgedBy, a.AcknowledgedByName),
		AcknowledgedAt: utcPtr(a.AcknowledgedAt),
		ResolvedBy:     optionalUser(a.ResolvedBy, a.ResolvedByName),
		ResolvedAt:     utcPtr(a.ResolvedAt),
		CanAck:         a.CanAck,
	}
}

func optionalUser(id *uuid.UUID, name pgtype.Text) *userRef {
	if id == nil {
		return nil
	}
	return &userRef{ID: *id, DisplayName: name.String}
}

func (a *API) listAlertRules(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	rules, err := a.alerts.ListRules(r.Context(), principal(r).User.ID, id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]alertRuleResponse, 0, len(rules))
	for _, rule := range rules {
		items = append(items, newAlertRuleResponse(rule))
	}
	httpx.JSON(w, http.StatusOK, listResponse[alertRuleResponse]{Items: items})
}

func (a *API) createAlertRule(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	req := struct {
		ServiceID *uuid.UUID        `json:"service_id"`
		Metric    service.AlertKind `json:"metric"`
		Operator  *string           `json:"operator"`
		Threshold *float64          `json:"threshold"`
		DurationS int               `json:"duration_s"`
		Severity  string            `json:"severity"`
		Enabled   bool              `json:"enabled"`
	}{Enabled: true}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	rule, err := a.alerts.CreateRule(r.Context(), a.actor(r), id, service.NewAlertRule{
		ServiceID: req.ServiceID, Kind: req.Metric, Operator: req.Operator, Threshold: req.Threshold,
		DurationS: req.DurationS, Severity: req.Severity, Enabled: req.Enabled,
	})
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusCreated, newAlertRuleResponse(rule))
}

func (a *API) updateAlertRule(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("rule_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Threshold *float64 `json:"threshold"`
		Operator  *string  `json:"operator"`
		DurationS *int     `json:"duration_s"`
		Severity  *string  `json:"severity"`
		Enabled   *bool    `json:"enabled"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	rule, err := a.alerts.UpdateRule(r.Context(), a.actor(r), id, service.AlertRulePatch(req))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newAlertRuleResponse(rule))
}

func (a *API) deleteAlertRule(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("rule_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.alerts.DeleteRule(r.Context(), a.actor(r), id); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) listAlerts(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	var filter service.AlertFilter
	if raw := query.Get("server_id"); raw != "" {
		id, err := httpx.ParseUUID(raw)
		if err != nil {
			httpx.WriteError(w, r, err)
			return
		}
		filter.ServerID = &id
	}
	if raw := query.Get("status"); raw != "" {
		for _, name := range strings.Split(raw, ",") {
			status := service.AlertStatus(name)
			if !status.Valid() {
				httpx.WriteError(w, r, apperr.ErrBadRequest)
				return
			}
			filter.Statuses = append(filter.Statuses, status)
		}
	}
	params, err := httpx.ParsePageParams(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	page, err := a.alerts.List(r.Context(), principal(r).User.ID, filter, params)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]alertResponse, 0, len(page.Items))
	for _, alert := range page.Items {
		items = append(items, newAlertResponse(alert))
	}
	httpx.JSON(w, http.StatusOK, httpx.NewPage(items, page.NextCursor))
}

func (a *API) getAlert(w http.ResponseWriter, r *http.Request) {
	a.answerAlert(w, r, func(id uuid.UUID) (service.Alert, error) {
		return a.alerts.Get(r.Context(), principal(r).User.ID, id)
	})
}

func (a *API) acknowledgeAlert(w http.ResponseWriter, r *http.Request) {
	a.answerAlert(w, r, func(id uuid.UUID) (service.Alert, error) {
		return a.alerts.Acknowledge(r.Context(), a.actor(r), id)
	})
}

func (a *API) resolveAlert(w http.ResponseWriter, r *http.Request) {
	a.answerAlert(w, r, func(id uuid.UUID) (service.Alert, error) {
		return a.alerts.Resolve(r.Context(), a.actor(r), id)
	})
}

// answerAlert is the common part of the routes about one alert.
func (a *API) answerAlert(w http.ResponseWriter, r *http.Request, do func(id uuid.UUID) (service.Alert, error)) {
	id, err := httpx.ParseUUID(r.PathValue("alert_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	alert, err := do(id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newAlertResponse(alert))
}
