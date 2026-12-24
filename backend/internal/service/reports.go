package service

import (
	"context"
	"fmt"
	"math"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

// reportTimezone is where the days of a report begin and end.
const reportTimezone = "Europe/Istanbul"

// Reports sums up what happened on a server, see docs/moduller/raporlar.md.
type Reports struct {
	store *repository.Store
	clk   clock.Clock
	auth  *authz.Authorizer
}

// NewReports returns a Reports service.
func NewReports(store *repository.Store, clk clock.Clock) *Reports {
	return &Reports{store: store, clk: clk, auth: authz.New(store)}
}

// Report is the summary of a period that ends now.
type Report struct {
	From, To time.Time
	// UptimePct is nil when the server was never online before To.
	UptimePct *float64
	Offline   time.Duration
	Commands  CommandCounts
	Alerts    repository.CountAlertsRow
	// Daily has one entry for each day up to today, the oldest first.
	Daily []DailyCommands
}

// CommandCounts are the start, stop and restart commands of a period. Total includes
// commands that have not finished, but not the denied ones.
type CommandCounts struct {
	Total, Succeeded, Failed, Denied int64
}

// DailyCommands is the number of commands on a calendar day.
type DailyCommands struct {
	Date  string // like 2026-01-31
	Count int64
}

// Get reports the last days of a server.
func (r *Reports) Get(ctx context.Context, userID, serverID uuid.UUID, days int) (Report, error) {
	if err := r.auth.Can(ctx, userID, serverID, authz.ReportView, nil); err != nil {
		return Report{}, err
	}
	now := r.clk.Now()
	report := Report{From: now.Add(-time.Duration(days) * day), To: now}

	events, err := r.store.ListServerStatusEvents(ctx, repository.ListServerStatusEventsParams{ServerID: serverID, Since: report.From, Until: report.To})
	if err != nil {
		return Report{}, fmt.Errorf("load status events: %w", err)
	}
	var measured time.Duration
	measured, report.Offline = availability(events, report.From, report.To)
	if measured > 0 {
		report.UptimePct = new(math.Round(1000*float64(measured-report.Offline)/float64(measured)) / 10)
	}
	if report.Alerts, err = r.store.CountAlerts(ctx, repository.CountAlertsParams{ServerID: serverID, Since: report.From, Until: report.To}); err != nil {
		return Report{}, fmt.Errorf("count alerts: %w", err)
	}
	if err := r.addCommands(ctx, serverID, days, &report); err != nil {
		return Report{}, err
	}
	return report, nil
}

// availability returns how long the state of a server is known between from and to, and
// how much of it the server was offline. events are its events in that period and the
// last one before it.
func availability(events []repository.ListServerStatusEventsRow, from, to time.Time) (measured, offline time.Duration) {
	if len(events) == 0 {
		return 0, 0
	}
	at := from
	// Before its first event a server was not there yet. That event is always online. If
	// the first one is offline, the cleanup has deleted an older one.
	if first := events[0]; first.Status == serverStatusOnline && first.OccurredAt.After(from) {
		at = first.OccurredAt
	}
	measured = to.Sub(at)
	down := false
	for _, event := range events {
		if event.OccurredAt.After(at) {
			if down {
				offline += event.OccurredAt.Sub(at)
			}
			at = event.OccurredAt
		}
		down = event.Status == serverStatusOffline
	}
	if down {
		offline += to.Sub(at)
	}
	return measured, offline
}

func (r *Reports) addCommands(ctx context.Context, serverID uuid.UUID, days int, report *Report) error {
	zone, err := time.LoadLocation(reportTimezone)
	if err != nil {
		return fmt.Errorf("load time zone: %w", err)
	}
	counts, err := r.store.CountCommandsPerDay(ctx, repository.CountCommandsPerDayParams{
		ServerID: serverID, Timezone: reportTimezone, Since: report.From, Until: report.To,
	})
	if err != nil {
		return fmt.Errorf("count commands: %w", err)
	}
	perDay := make(map[string]int64, len(counts))
	for _, c := range counts {
		perDay[c.Day] = c.Total
		report.Commands.Total += c.Total
		report.Commands.Succeeded += c.Succeeded
		report.Commands.Failed += c.Failed
	}
	// The period is not made of whole days. The part of a day at its start has no entry.
	today := report.To.In(zone)
	for i := days - 1; i >= 0; i-- {
		date := today.AddDate(0, 0, -i).Format(time.DateOnly)
		report.Daily = append(report.Daily, DailyCommands{Date: date, Count: perDay[date]})
	}
	report.Commands.Denied, err = r.store.CountDeniedCommands(ctx, repository.CountDeniedCommandsParams{ServerID: serverID, Since: report.From, Until: report.To})
	if err != nil {
		return fmt.Errorf("count denied commands: %w", err)
	}
	return nil
}
