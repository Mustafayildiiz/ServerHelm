-- name: CreateAlertRule :exec
INSERT INTO alert_rules (server_id, service_id, metric, operator, threshold, duration_s, severity, enabled, created_by, created_at)
VALUES (@server_id, @service_id, @metric, @operator, @threshold, @duration_s, @severity, @enabled, @created_by, @created_at);
