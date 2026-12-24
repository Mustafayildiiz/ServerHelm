package handler

import (
	"net/http"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
)

// reportDays are the values of the query parameter days.
var reportDays = map[string]int{"7": 7, "30": 30, "90": 90}

func (a *API) reportRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/reports", Access: AccessVerified, Handler: a.getReport},
	}
}

type reportResponse struct {
	Days           int                     `json:"days"`
	From           time.Time               `json:"from"`
	To             time.Time               `json:"to"`
	UptimePct      *float64                `json:"uptime_pct"`
	OfflineSeconds int64                   `json:"offline_seconds"`
	Commands       reportCommandsResponse  `json:"commands"`
	Alerts         reportAlertsResponse    `json:"alerts"`
	DailyCommands  []dailyCommandsResponse `json:"daily_commands"`
}

type reportCommandsResponse struct {
	Total     int64 `json:"total"`
	Succeeded int64 `json:"succeeded"`
	Failed    int64 `json:"failed"`
	Denied    int64 `json:"denied"`
}

type reportAlertsResponse struct {
	Opened   int64 `json:"opened"`
	Resolved int64 `json:"resolved"`
}

type dailyCommandsResponse struct {
	Date  string `json:"date"`
	Count int64  `json:"count"`
}

func (a *API) getReport(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	days, ok := reportDays[r.URL.Query().Get("days")]
	if !ok {
		httpx.WriteError(w, r, apperr.ErrBadRequest)
		return
	}
	report, err := a.reports.Get(r.Context(), principal(r).User.ID, id, days)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	daily := make([]dailyCommandsResponse, 0, len(report.Daily))
	for _, d := range report.Daily {
		daily = append(daily, dailyCommandsResponse(d))
	}
	httpx.JSON(w, http.StatusOK, reportResponse{
		Days:           days,
		From:           report.From,
		To:             report.To,
		UptimePct:      report.UptimePct,
		OfflineSeconds: int64(report.Offline.Round(time.Second) / time.Second),
		Commands:       reportCommandsResponse(report.Commands),
		Alerts:         reportAlertsResponse(report.Alerts),
		DailyCommands:  daily,
	})
}
