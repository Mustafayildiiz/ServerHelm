package handler

import (
	"encoding/json"
	"net/http"
	"net/url"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

func (a *API) auditRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/audit-logs", Access: AccessVerified, Handler: a.listAuditLogs},
	}
}

type auditLogResponse struct {
	ID         uuid.UUID       `json:"id"`
	Actor      *userRef        `json:"actor"`
	Action     string          `json:"action"`
	Result     string          `json:"result"`
	TargetType *string         `json:"target_type"`
	TargetID   *uuid.UUID      `json:"target_id"`
	Metadata   json.RawMessage `json:"metadata"`
	CreatedAt  time.Time       `json:"created_at"`
}

func newAuditLogResponse(l repository.ListAuditLogsRow) auditLogResponse {
	return auditLogResponse{
		ID:         l.ID,
		Actor:      optionalUser(l.ActorUserID, l.ActorName),
		Action:     l.Action,
		Result:     l.Result,
		TargetType: textPtr(l.TargetType),
		TargetID:   l.TargetID,
		Metadata:   l.Metadata,
		CreatedAt:  l.CreatedAt.UTC(),
	}
}

func (a *API) listAuditLogs(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	filter, err := parseAuditFilter(r.URL.Query())
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	params, err := httpx.ParsePageParams(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	page, err := a.audit.List(r.Context(), principal(r).User.ID, id, filter, params)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]auditLogResponse, 0, len(page.Items))
	for _, l := range page.Items {
		items = append(items, newAuditLogResponse(l))
	}
	httpx.JSON(w, http.StatusOK, httpx.NewPage(items, page.NextCursor))
}

func parseAuditFilter(query url.Values) (service.AuditFilter, error) {
	filter := service.AuditFilter{
		Name: httpx.Trim(query.Get("q")), Result: service.AuditResult(query.Get("result")), Action: query.Get("action"),
	}
	if !validSearch(filter.Name) || !validSearch(filter.Action) || (filter.Result != "" && !filter.Result.Valid()) {
		return service.AuditFilter{}, apperr.ErrBadRequest
	}
	if raw := query.Get("user_id"); raw != "" {
		id, err := httpx.ParseUUID(raw)
		if err != nil {
			return service.AuditFilter{}, err
		}
		filter.ActorID = &id
	}
	var err error
	if filter.From, err = queryTime(query, "from"); err != nil {
		return service.AuditFilter{}, err
	}
	if filter.To, err = queryTime(query, "to"); err != nil {
		return service.AuditFilter{}, err
	}
	return filter, nil
}
