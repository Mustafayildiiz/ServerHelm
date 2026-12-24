package service

import (
	"context"
	"errors"
	"fmt"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	// samplesToRecover is how many samples in a row must be fine to end a metric alert.
	samplesToRecover = 2
	// sampleInterval is how often an agent sends a sample.
	sampleInterval = 30 * time.Second
)

// Evaluate checks all enabled alert rules once. It opens the alerts whose condition has
// held for long enough, with their notifications, and ends those whose condition is over.
// One server that fails does not stop the others.
func (a *Alerts) Evaluate(ctx context.Context) error {
	servers, err := a.store.ListServersWithAlertRules(ctx)
	if err != nil {
		return fmt.Errorf("list servers with alert rules: %w", err)
	}
	var failed []error
	for _, serverID := range servers {
		err := a.store.InTx(ctx, func(q *repository.Queries) error {
			return a.evaluateServer(ctx, q, serverID)
		})
		if err != nil && !errors.Is(err, apperr.ErrNotFound) { // deleted meanwhile
			failed = append(failed, fmt.Errorf("server %s: %w", serverID, err))
		}
	}
	return errors.Join(failed...)
}

func (a *Alerts) evaluateServer(ctx context.Context, q *repository.Queries, serverID uuid.UUID) error {
	server, err := lockServer(ctx, q, serverID)
	if err != nil {
		return err
	}
	if server.Status == serverStatusPending || server.LastSeenAt == nil {
		return nil // unpaired meanwhile
	}
	rules, err := q.ListAlertRules(ctx, repository.ListAlertRulesParams{ServerID: serverID, OnlyEnabled: true})
	if err != nil {
		return fmt.Errorf("load alert rules: %w", err)
	}
	active, err := q.ListActiveAlerts(ctx, serverID)
	if err != nil {
		return fmt.Errorf("load active alerts: %w", err)
	}

	now := a.clk.Now()
	// While the server is offline nobody knows how it is doing, so the rules about it
	// neither open nor end an alert. The status alone may be a few seconds late.
	offline := server.Status == serverStatusOffline || server.LastSeenAt.Before(now.Add(-a.offlineAfter))
	var samples []repository.ListAlertSamplesRow
	var services []repository.ListServiceConditionsRow
	if !offline {
		if samples, err = loadAlertSamples(ctx, q, serverID, rules, now); err != nil {
			return err
		}
		if services, err = q.ListServiceConditions(ctx, serverID); err != nil {
			return fmt.Errorf("load service conditions: %w", err)
		}
	}
	for _, rule := range rules {
		var conditions []condition
		switch kind := AlertKind(rule.Metric); {
		case kind == AlertAgentOffline:
			conditions = []condition{heartbeatCondition(rule, server, now)}
		case offline:
		case kind == AlertServiceDown:
			conditions = serviceConditions(rule, server, services, now)
		default:
			conditions = []condition{metricCondition(rule, server, samples, now)}
		}
		for _, c := range conditions {
			if err := settle(ctx, q, rule, c, active, now); err != nil {
				return err
			}
		}
	}
	return nil
}

// condition is what a rule finds at one moment, about a service or the whole server.
type condition struct {
	serviceID *uuid.UUID
	// violated is true when the rule has been broken for as long as it says.
	violated bool
	// fineAt is the last moment at which all was well. It ends an alert opened before.
	fineAt time.Time
	// These describe a new alert.
	value       pgtype.Float4
	title, body string
}

// settle ends the active alert of the rule if c says so, and opens one if there is none.
func settle(ctx context.Context, q *repository.Queries, rule repository.AlertRule, c condition, active []repository.ListActiveAlertsRow, now time.Time) error {
	for _, alert := range active {
		if alert.RuleID != rule.ID || !sameService(alert.ServiceID, c.serviceID) {
			continue
		}
		if c.fineAt.Before(alert.OpenedAt) {
			return nil // still the same problem
		}
		if err := q.ClearAlerts(ctx, repository.ClearAlertsParams{ServerID: rule.ServerID, ID: &alert.ID, Now: &now}); err != nil {
			return fmt.Errorf("resolve alert: %w", err)
		}
	}
	if !c.violated {
		return nil
	}
	alertID, err := q.CreateAlert(ctx, repository.CreateAlertParams{
		RuleID: rule.ID, ServerID: rule.ServerID, ServiceID: c.serviceID, Metric: rule.Metric, Severity: rule.Severity,
		Threshold: rule.Threshold, Value: c.value, Title: c.title, OpenedAt: now,
	})
	if err != nil {
		return fmt.Errorf("open alert: %w", err)
	}
	return notifyMembers(ctx, q, rule, alertID, c.title, c.body, now)
}

func sameService(a, b *uuid.UUID) bool {
	if a == nil || b == nil {
		return a == b
	}
	return *a == *b
}

// heartbeatCondition is violated when the agent has been silent for too long.
func heartbeatCondition(rule repository.AlertRule, server repository.Server, now time.Time) condition {
	return condition{
		violated: now.Sub(*server.LastSeenAt) > ruleDuration(rule),
		fineAt:   *server.LastSeenAt,
		title:    "Ajan çevrimdışı",
		body:     fmt.Sprintf("%s · %s yanıt vermiyor", server.Name, durationText(rule.DurationS)),
	}
}

// serviceConditions are violated for services that ran before and stopped although nobody
// asked for it in the app.
func serviceConditions(rule repository.AlertRule, server repository.Server, services []repository.ListServiceConditionsRow, now time.Time) []condition {
	var out []condition
	for _, s := range services {
		if rule.ServiceID != nil && *rule.ServiceID != s.ID {
			continue
		}
		state := RunState(s.Status)
		out = append(out, condition{
			serviceID: &s.ID,
			violated: (state == StateStopped || state == StateMissing) && !s.StopExpected && !s.Changing &&
				now.Sub(s.UnchangedSince) >= ruleDuration(rule),
			fineAt: s.LastUpAt,
			title:  s.Name + " durdu",
			body:   server.Name + " · beklenmedik şekilde durdu",
		})
	}
	return out
}

// loadAlertSamples loads what the metric rules look at, newest first.
func loadAlertSamples(ctx context.Context, q *repository.Queries, serverID uuid.UUID, rules []repository.AlertRule, now time.Time) ([]repository.ListAlertSamplesRow, error) {
	var longest time.Duration
	for _, rule := range rules {
		if rule.Threshold.Valid {
			longest = max(longest, ruleDuration(rule))
		}
	}
	if longest == 0 {
		return nil, nil // no metric rule
	}
	samples, err := q.ListAlertSamples(ctx, repository.ListAlertSamplesParams{ServerID: serverID, Since: now.Add(-longest)})
	if err != nil {
		return nil, fmt.Errorf("load samples: %w", err)
	}
	return samples, nil
}

// metricCondition is violated when every sample of the rule's duration is beyond the
// threshold and at least 80 % of the expected samples have arrived. The window has no end:
// the clock of an agent may be a little ahead.
func metricCondition(rule repository.AlertRule, server repository.Server, samples []repository.ListAlertSamplesRow, now time.Time) condition {
	since := now.Add(-ruleDuration(rule))
	var newest pgtype.Float4
	arrived, inWindow, beyondInWindow, fineInARow := 0, 0, 0, 0
	for _, sample := range samples {
		value := sampleValue(AlertKind(rule.Metric), sample)
		if !value.Valid {
			continue // no temperature sensor
		}
		if arrived == 0 {
			newest = value
		}
		beyond := isBeyond(rule, value.Float32)
		if !beyond && fineInARow == arrived {
			fineInARow++
		}
		arrived++
		if sample.Ts.After(since) {
			inWindow++
			if beyond {
				beyondInWindow++
			}
		}
	}
	c := condition{value: newest}
	c.violated = inWindow > 0 && beyondInWindow == inWindow &&
		time.Duration(inWindow)*sampleInterval*10 >= ruleDuration(rule)*8
	if fineInARow >= samplesToRecover {
		c.fineAt = now
	}
	c.title, c.body = metricText(rule, server.Name, newest.Float32)
	return c
}

func sampleValue(kind AlertKind, s repository.ListAlertSamplesRow) pgtype.Float4 {
	switch kind {
	case AlertCPU:
		return pgtype.Float4{Float32: s.CpuPct, Valid: true}
	case AlertMem:
		return pgtype.Float4{Float32: s.MemPct, Valid: true}
	case AlertDisk:
		return pgtype.Float4{Float32: s.DiskPct, Valid: true}
	default:
		return s.TempC
	}
}

func isBeyond(rule repository.AlertRule, value float32) bool {
	if rule.Operator.String == operatorBelow {
		return value < rule.Threshold.Float32
	}
	return value > rule.Threshold.Float32
}

// metricText returns the title and the notification text of a metric alert, see
// docs/18-metinler.md.
func metricText(rule repository.AlertRule, serverName string, value float32) (title, body string) {
	rounded := math.Round(float64(value))
	threshold := strings.Replace(strconv.FormatFloat(float64(rule.Threshold.Float32), 'f', -1, 32), ".", ",", 1)
	switch AlertKind(rule.Metric) {
	case AlertCPU:
		title, threshold = fmt.Sprintf("CPU %%%.0f", rounded), "%"+threshold
	case AlertMem:
		title, threshold = fmt.Sprintf("RAM %%%.0f", rounded), "%"+threshold
	case AlertDisk:
		title, threshold = fmt.Sprintf("Disk %%%.0f", rounded), "%"+threshold
	default:
		title, threshold = fmt.Sprintf("Sıcaklık %.0f °C", rounded), threshold+" °C"
	}
	side := "üzerinde"
	if rule.Operator.String == operatorBelow {
		side = "altında"
	}
	return title, fmt.Sprintf("%s · son %s %s %s", serverName, durationText(rule.DurationS), threshold, side)
}

// durationText is {süre} in docs/18-metinler.md. Whole minutes only.
func durationText(seconds int32) string {
	if seconds < 60 {
		return fmt.Sprintf("%d saniyedir", seconds)
	}
	return fmt.Sprintf("%d dakikadır", seconds/60)
}

func ruleDuration(rule repository.AlertRule) time.Duration {
	return time.Duration(rule.DurationS) * time.Second
}
