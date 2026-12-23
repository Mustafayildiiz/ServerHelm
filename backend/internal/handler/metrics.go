package handler

import (
	"net/http"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

// maxSamples is how many samples one request may carry.
const maxSamples = 120

func (a *API) metricRoutes() []Route {
	return []Route{
		{Method: http.MethodGet, Path: "/api/v1/servers/{id}/metrics", Access: AccessVerified, Handler: a.getMetrics},
	}
}

// pointResponse keeps float32 for the same reason as metricsResponse.
type pointResponse struct {
	TS      time.Time `json:"ts"`
	CPUAvg  float32   `json:"cpu_avg"`
	CPUMax  float32   `json:"cpu_max"`
	MemAvg  float32   `json:"mem_avg"`
	MemMax  float32   `json:"mem_max"`
	DiskMax float32   `json:"disk_max"`
	TempMax *float32  `json:"temp_max"`
}

func (a *API) getMetrics(w http.ResponseWriter, r *http.Request) {
	id, err := httpx.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	chartRange := service.ChartRange(r.URL.Query().Get("range"))
	if !chartRange.Valid() {
		httpx.WriteError(w, r, apperr.ErrBadRequest)
		return
	}
	chart, err := a.metrics.Chart(r.Context(), principal(r).User.ID, id, chartRange)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	points := make([]pointResponse, 0, len(chart.Points))
	for _, p := range chart.Points {
		point := pointResponse{
			TS: p.BucketStart.UTC(), CPUAvg: p.CpuAvg, CPUMax: p.CpuMax, MemAvg: p.MemAvg, MemMax: p.MemMax, DiskMax: p.DiskMax,
		}
		if p.TempMax.Valid {
			point.TempMax = &p.TempMax.Float32
		}
		points = append(points, point)
	}
	httpx.JSON(w, http.StatusOK, struct {
		Range         service.ChartRange `json:"range"`
		BucketSeconds int                `json:"bucket_seconds"`
		Points        []pointResponse    `json:"points"`
	}{chartRange, int(chart.Bucket / time.Second), points})
}

func (a *API) ingestMetrics(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Samples []struct {
			TS       time.Time `json:"ts"`
			CPUPct   *float64  `json:"cpu_pct"`
			MemPct   *float64  `json:"mem_pct"`
			DiskPct  *float64  `json:"disk_pct"`
			TempC    *float64  `json:"temp_c"`
			NetRxBps *int64    `json:"net_rx_bps"`
			NetTxBps *int64    `json:"net_tx_bps"`
		} `json:"samples"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	if req.Samples == nil || len(req.Samples) > maxSamples {
		v.Add("samples", invalidValue)
	}
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	samples := make([]service.Sample, 0, len(req.Samples))
	for _, s := range req.Samples {
		samples = append(samples, service.Sample(s))
	}
	dropped, err := a.metrics.Ingest(r.Context(), agentPrincipal(r), samples)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, struct {
		Accepted int `json:"accepted"`
		Dropped  int `json:"dropped"`
	}{len(samples) - dropped, dropped})
}
