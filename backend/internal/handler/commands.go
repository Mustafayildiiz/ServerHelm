package handler

import (
	"encoding/json"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

// defaultLogLines is how many log lines a request without a number gets.
const defaultLogLines = 200

func (a *API) commandRoutes() []Route {
	return []Route{
		{Method: http.MethodPost, Path: "/api/v1/services/{service_id}/commands", Access: AccessVerified, Handler: a.createCommand},
		{Method: http.MethodPost, Path: "/api/v1/services/{service_id}/logs", Access: AccessVerified, Handler: a.requestLogs},
		{Method: http.MethodGet, Path: "/api/v1/commands/{command_id}", Access: AccessVerified, Handler: a.getCommand},
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/commands", Access: AccessVerified, Handler: a.listCommands},
	}
}

type commandResponse struct {
	ID          uuid.UUID              `json:"id"`
	ServerID    uuid.UUID              `json:"server_id"`
	ServiceID   uuid.UUID              `json:"service_id"`
	ServiceName string                 `json:"service_name"`
	Action      string                 `json:"action"`
	Args        json.RawMessage        `json:"args"`
	Status      string                 `json:"status"`
	RequestedBy userRef                `json:"requested_by"`
	CreatedAt   time.Time              `json:"created_at"`
	SentAt      *time.Time             `json:"sent_at"`
	AckedAt     *time.Time             `json:"acked_at"`
	FinishedAt  *time.Time             `json:"finished_at"`
	ExpiresAt   time.Time              `json:"expires_at"`
	Result      *commandResultResponse `json:"result"`
}

type commandResultResponse struct {
	Success bool    `json:"success"`
	Message *string `json:"message"`
	Output  *string `json:"output"`
}

func newCommandResponse(c repository.ListCommandsRow) commandResponse {
	res := commandResponse{
		ID:          c.ID,
		ServerID:    c.ServerID,
		ServiceID:   c.ServiceID,
		ServiceName: c.ServiceName,
		Action:      c.Action,
		Args:        c.Args,
		Status:      c.Status,
		RequestedBy: userRef{ID: c.RequestedBy, DisplayName: c.RequestedByName},
		CreatedAt:   c.CreatedAt.UTC(),
		SentAt:      utcPtr(c.SentAt),
		AckedAt:     utcPtr(c.AckedAt),
		FinishedAt:  utcPtr(c.FinishedAt),
		ExpiresAt:   c.ExpiresAt.UTC(),
	}
	if c.Success.Valid {
		res.Result = &commandResultResponse{Success: c.Success.Bool, Message: textPtr(c.Message), Output: textPtr(c.Output)}
	}
	return res
}

func (a *API) createCommand(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Action         service.Action `json:"action"`
		IdempotencyKey uuid.UUID      `json:"idempotency_key"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	switch req.Action {
	case service.ActionStart, service.ActionStop, service.ActionRestart:
	default: // logs have their own route
		v.Add("action", invalidValue)
	}
	a.queueCommand(w, r, v, service.CommandRequest{Action: req.Action, IdempotencyKey: req.IdempotencyKey})
}

func (a *API) requestLogs(w http.ResponseWriter, r *http.Request) {
	req := struct {
		Lines          int       `json:"lines"`
		IdempotencyKey uuid.UUID `json:"idempotency_key"`
	}{Lines: defaultLogLines}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	v.Lines("lines", req.Lines)
	a.queueCommand(w, r, v, service.CommandRequest{Action: service.ActionLogsTail, Lines: req.Lines, IdempotencyKey: req.IdempotencyKey})
}

// queueCommand is the common part of the two routes that create a command.
func (a *API) queueCommand(w http.ResponseWriter, r *http.Request, v *httpx.Validator, req service.CommandRequest) {
	id, err := httpx.ParseUUID(r.PathValue("service_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if req.IdempotencyKey == uuid.Nil {
		v.Add("idempotency_key", invalidValue)
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	req.ServiceID = id
	command, created, err := a.commands.Create(r.Context(), a.actor(r), req)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	status := http.StatusOK // a repeated request
	if created {
		status = http.StatusAccepted
	}
	httpx.JSON(w, status, newCommandResponse(command))
}

func (a *API) getCommand(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("command_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	command, err := a.commands.Get(r.Context(), principal(r).User.ID, id)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newCommandResponse(command))
}

func (a *API) listCommands(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	filter, err := parseCommandFilter(r.URL.Query())
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	params, err := httpx.ParsePageParams(r)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	page, err := a.commands.List(r.Context(), principal(r).User.ID, id, filter, params)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	items := make([]commandResponse, 0, len(page.Items))
	for _, c := range page.Items {
		items = append(items, newCommandResponse(c))
	}
	httpx.JSON(w, http.StatusOK, httpx.NewPage(items, page.NextCursor))
}

func parseCommandFilter(query url.Values) (service.CommandFilter, error) {
	var filter service.CommandFilter
	if raw := query.Get("service_id"); raw != "" {
		id, err := httpx.ParseUUID(raw)
		if err != nil {
			return service.CommandFilter{}, err
		}
		filter.ServiceID = &id
	}
	if raw := query.Get("status"); raw != "" {
		for _, name := range strings.Split(raw, ",") {
			status := service.CommandStatus(name)
			if !status.Valid() {
				return service.CommandFilter{}, apperr.ErrBadRequest
			}
			filter.Statuses = append(filter.Statuses, status)
		}
	}
	var err error
	if filter.From, err = queryTime(query, "from"); err != nil {
		return service.CommandFilter{}, err
	}
	if filter.To, err = queryTime(query, "to"); err != nil {
		return service.CommandFilter{}, err
	}
	return filter, nil
}

// queryTime reads an optional RFC 3339 query parameter.
func queryTime(query url.Values, key string) (*time.Time, error) {
	raw := query.Get(key)
	if raw == "" {
		return nil, nil
	}
	t, err := time.Parse(time.RFC3339, raw)
	if err != nil {
		return nil, apperr.Wrap(apperr.CodeBadRequest, err)
	}
	return &t, nil
}

type agentCommandResponse struct {
	ID          uuid.UUID       `json:"id"`
	Action      string          `json:"action"`
	ExternalRef string          `json:"external_ref"`
	Args        json.RawMessage `json:"args"`
	ExpiresAt   time.Time       `json:"expires_at"`
}

func (a *API) pollCommands(w http.ResponseWriter, r *http.Request) {
	delivered, err := a.commands.Poll(r.Context(), agentPrincipal(r))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	commands := make([]agentCommandResponse, 0, len(delivered))
	for _, c := range delivered {
		commands = append(commands, agentCommandResponse{
			ID: c.ID, Action: c.Action, ExternalRef: c.ExternalRef, Args: c.Args, ExpiresAt: c.ExpiresAt.UTC(),
		})
	}
	httpx.JSON(w, http.StatusOK, struct {
		Commands []agentCommandResponse `json:"commands"`
	}{commands})
}

func (a *API) ackCommand(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("command_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.commands.Ack(r.Context(), agentPrincipal(r), id); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) finishCommand(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("command_id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	var req struct {
		Outcome service.CommandStatus `json:"outcome"`
		Message string                `json:"message"`
		Output  *string               `json:"output"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	switch req.Outcome {
	case service.CommandSucceeded, service.CommandFailed, service.CommandRejected:
	default:
		v.Add("outcome", invalidValue)
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.commands.Finish(r.Context(), agentPrincipal(r), id, service.CommandResult{
		Outcome: req.Outcome, Message: req.Message, Output: req.Output,
	}); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}
