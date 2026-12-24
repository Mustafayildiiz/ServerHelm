package service

import (
	"context"
	"errors"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	operatorAbove = "gt"
	operatorBelow = "lt"

	severityWarning  = "warning"
	severityCritical = "critical"

	auditAlertRuleCreated = "alert_rule.created"
	auditAlertRuleUpdated = "alert_rule.updated"
	auditAlertRuleDeleted = "alert_rule.deleted"
	auditTargetAlertRule  = "alert_rule"

	// invalidValue is the text for a field that has none of its own in docs/18-metinler.md.
	invalidValue = "Geçersiz değer."
)

// AlertKind is what an alert rule watches: one of the metrics or a state.
type AlertKind string

// Alert kinds from docs/moduller/uyarilar-ve-bildirimler.md.
const (
	AlertCPU          AlertKind = "cpu"
	AlertMem          AlertKind = "mem"
	AlertDisk         AlertKind = "disk"
	AlertTemp         AlertKind = "temp"
	AlertAgentOffline AlertKind = "agent_offline"
	AlertServiceDown  AlertKind = "service_down"
)

// AlertRulePatch holds the fields to change; nil leaves a field as it is.
type AlertRulePatch struct {
	Threshold *float64
	Operator  *string
	DurationS *int
	Severity  *string
	Enabled   *bool
}

// NewAlertRule describes a rule to create. Metrics need an operator and a threshold, the
// other kinds must not have them.
type NewAlertRule struct {
	ServiceID *uuid.UUID // only for AlertServiceDown; nil watches all services
	Kind      AlertKind
	Operator  *string
	Threshold *float64
	DurationS int
	Severity  string
	Enabled   bool
}

func (r NewAlertRule) validate() error {
	v := httpx.NewValidator()
	switch r.Kind {
	case AlertCPU, AlertMem, AlertDisk, AlertTemp:
		maxThreshold := 100.0
		if r.Kind == AlertTemp {
			maxThreshold = 120
		}
		if r.Operator == nil || (*r.Operator != operatorAbove && *r.Operator != operatorBelow) {
			v.Add("operator", invalidValue)
		}
		if r.Threshold == nil {
			v.Add("threshold", invalidValue)
		} else {
			v.Threshold("threshold", *r.Threshold, 1, maxThreshold)
		}
		v.DurationS("duration_s", r.DurationS, 60, 3600)
	case AlertAgentOffline, AlertServiceDown:
		if r.Operator != nil {
			v.Add("operator", invalidValue)
		}
		if r.Threshold != nil {
			v.Add("threshold", invalidValue)
		}
		minDuration := 10
		if r.Kind == AlertAgentOffline {
			minDuration = 90
		}
		v.DurationS("duration_s", r.DurationS, minDuration, 3600)
	default:
		v.Add("metric", invalidValue)
	}
	if r.ServiceID != nil && r.Kind != AlertServiceDown {
		v.Add("service_id", invalidValue)
	}
	if r.Severity != severityWarning && r.Severity != severityCritical {
		v.Add("severity", invalidValue)
	}
	return v.Err()
}

func operatorColumn(operator *string) pgtype.Text {
	if operator == nil {
		return pgtype.Text{}
	}
	return pgtype.Text{String: *operator, Valid: true}
}

func thresholdColumn(threshold *float64) pgtype.Float4 {
	if threshold == nil {
		return pgtype.Float4{}
	}
	return pgtype.Float4{Float32: float32(*threshold), Valid: true}
}

// ListRules returns the alert rules of the server.
func (a *Alerts) ListRules(ctx context.Context, userID, serverID uuid.UUID) ([]repository.AlertRule, error) {
	if err := a.auth.Can(ctx, userID, serverID, authz.AlertManage, nil); err != nil {
		return nil, err
	}
	rules, err := a.store.ListAlertRules(ctx, repository.ListAlertRulesParams{ServerID: serverID})
	if err != nil {
		return nil, fmt.Errorf("load alert rules: %w", err)
	}
	return rules, nil
}

// CreateRule adds an alert rule to the server.
func (a *Alerts) CreateRule(ctx context.Context, actor Actor, serverID uuid.UUID, rule NewAlertRule) (repository.AlertRule, error) {
	var created repository.AlertRule
	err := changeServer(ctx, a.store, actor, serverID, authz.AlertManage, func(q *repository.Queries) error {
		if err := rule.validate(); err != nil {
			return err
		}
		if rule.ServiceID != nil {
			service, err := getService(ctx, q, *rule.ServiceID)
			if err != nil && !errors.Is(err, apperr.ErrNotFound) {
				return err
			}
			if err != nil || service.ServerID != serverID {
				return apperr.Validation(map[string]string{"service_id": invalidValue})
			}
		}
		var err error
		created, err = q.CreateAlertRule(ctx, repository.CreateAlertRuleParams{
			ServerID: serverID, ServiceID: rule.ServiceID, Metric: string(rule.Kind),
			Operator: operatorColumn(rule.Operator), Threshold: thresholdColumn(rule.Threshold),
			DurationS: int32(rule.DurationS), Severity: rule.Severity, Enabled: rule.Enabled,
			CreatedBy: &actor.UserID, CreatedAt: a.clk.Now(),
		})
		if err != nil {
			return fmt.Errorf("create alert rule: %w", err)
		}
		return a.recordRule(ctx, q, actor, created, auditAlertRuleCreated, nil)
	})
	return created, err
}

// UpdateRule changes an alert rule. An alert that is already open keeps the values it was
// opened with, but ends by the new ones. Disabling the rule ends its alerts at once. A
// patch that changes nothing succeeds without an audit record.
func (a *Alerts) UpdateRule(ctx context.Context, actor Actor, ruleID uuid.UUID, patch AlertRulePatch) (repository.AlertRule, error) {
	var updated repository.AlertRule
	err := a.changeRule(ctx, actor, ruleID, func(q *repository.Queries, old repository.AlertRule) error {
		rule := NewAlertRule{ServiceID: old.ServiceID, Kind: AlertKind(old.Metric), DurationS: int(old.DurationS), Severity: old.Severity, Enabled: old.Enabled}
		if old.Operator.Valid {
			rule.Operator = &old.Operator.String
		}
		if old.Threshold.Valid {
			rule.Threshold = new(float64(old.Threshold.Float32))
		}
		if patch.Operator != nil {
			rule.Operator = patch.Operator
		}
		if patch.Threshold != nil {
			rule.Threshold = patch.Threshold
		}
		if patch.DurationS != nil {
			rule.DurationS = *patch.DurationS
		}
		if patch.Severity != nil {
			rule.Severity = *patch.Severity
		}
		if patch.Enabled != nil {
			rule.Enabled = *patch.Enabled
		}
		if err := rule.validate(); err != nil {
			return err
		}
		var err error
		updated, err = q.UpdateAlertRule(ctx, repository.UpdateAlertRuleParams{
			ID: old.ID, Operator: operatorColumn(rule.Operator), Threshold: thresholdColumn(rule.Threshold),
			DurationS: int32(rule.DurationS), Severity: rule.Severity, Enabled: rule.Enabled,
		})
		if err != nil {
			return fmt.Errorf("update alert rule: %w", err)
		}
		changes := ruleChanges(old, updated)
		if len(changes) == 0 {
			return nil
		}
		if !updated.Enabled {
			if err := a.clearRule(ctx, q, updated); err != nil {
				return err
			}
		}
		return a.recordRule(ctx, q, actor, updated, auditAlertRuleUpdated, changes)
	})
	return updated, err
}

// DeleteRule removes an alert rule and ends its alerts, which stay in the history.
func (a *Alerts) DeleteRule(ctx context.Context, actor Actor, ruleID uuid.UUID) error {
	return a.changeRule(ctx, actor, ruleID, func(q *repository.Queries, rule repository.AlertRule) error {
		// Before the delete: rule_id is a foreign key that the delete sets to NULL.
		if err := a.clearRule(ctx, q, rule); err != nil {
			return err
		}
		if err := q.DeleteAlertRule(ctx, rule.ID); err != nil {
			return fmt.Errorf("delete alert rule: %w", err)
		}
		return a.recordRule(ctx, q, actor, rule, auditAlertRuleDeleted, nil)
	})
}

// changeRule runs fn under the lock on the rule's server, for an actor who may manage its
// rules.
func (a *Alerts) changeRule(ctx context.Context, actor Actor, ruleID uuid.UUID, fn func(q *repository.Queries, rule repository.AlertRule) error) error {
	rule, err := getAlertRule(ctx, a.store.Queries, ruleID)
	if err != nil {
		return err
	}
	return changeServer(ctx, a.store, actor, rule.ServerID, authz.AlertManage, func(q *repository.Queries) error {
		rule, err := getAlertRule(ctx, q, ruleID) // as the change before this one left it
		if err != nil {
			return err
		}
		return fn(q, rule)
	})
}

func (a *Alerts) clearRule(ctx context.Context, q *repository.Queries, rule repository.AlertRule) error {
	if err := q.ClearAlerts(ctx, repository.ClearAlertsParams{ServerID: rule.ServerID, RuleID: &rule.ID, Now: new(a.clk.Now())}); err != nil {
		return fmt.Errorf("resolve alerts of a rule: %w", err)
	}
	return nil
}

func (a *Alerts) recordRule(ctx context.Context, q *repository.Queries, actor Actor, rule repository.AlertRule, action string, changes map[string]AuditChange) error {
	metadata := map[string]any{"metric": rule.Metric}
	if changes != nil {
		metadata["changes"] = changes
	}
	return a.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &rule.ServerID, Action: action,
		TargetType: auditTargetAlertRule, TargetID: &rule.ID, Metadata: metadata,
	})
}

func ruleChanges(old, updated repository.AlertRule) map[string]AuditChange {
	changes := map[string]AuditChange{}
	if updated.Operator != old.Operator {
		changes["operator"] = AuditChange{Old: old.Operator, New: updated.Operator}
	}
	if updated.Threshold != old.Threshold {
		changes["threshold"] = AuditChange{Old: old.Threshold.Float32, New: updated.Threshold.Float32}
	}
	if updated.DurationS != old.DurationS {
		changes["duration_s"] = AuditChange{Old: old.DurationS, New: updated.DurationS}
	}
	if updated.Severity != old.Severity {
		changes["severity"] = AuditChange{Old: old.Severity, New: updated.Severity}
	}
	if updated.Enabled != old.Enabled {
		changes["enabled"] = AuditChange{Old: old.Enabled, New: updated.Enabled}
	}
	return changes
}

func getAlertRule(ctx context.Context, q *repository.Queries, ruleID uuid.UUID) (repository.AlertRule, error) {
	rule, err := q.GetAlertRule(ctx, ruleID)
	if errors.Is(err, pgx.ErrNoRows) {
		return repository.AlertRule{}, apperr.ErrNotFound
	}
	if err != nil {
		return repository.AlertRule{}, fmt.Errorf("load alert rule: %w", err)
	}
	return rule, nil
}
