-- name: CreateAlertRule :one
INSERT INTO alert_rules (server_id, service_id, metric, operator, threshold, duration_s, severity, enabled, created_by, created_at)
VALUES (@server_id, @service_id, @metric, @operator, @threshold, @duration_s, @severity, @enabled, @created_by, @created_at)
RETURNING *;

-- name: GetAlertRule :one
SELECT *
FROM alert_rules
WHERE id = $1;

-- name: ListAlertRules :many
-- Oldest first. The rules that come with a server are equally old and keep the order of
-- the documents.
SELECT *
FROM alert_rules
WHERE server_id = @server_id AND (enabled OR NOT @only_enabled::boolean)
ORDER BY created_at, array_position(ARRAY['cpu', 'mem', 'disk', 'temp', 'agent_offline', 'service_down'], metric), id;

-- name: UpdateAlertRule :one
UPDATE alert_rules
SET operator = @operator, threshold = @threshold, duration_s = @duration_s, severity = @severity, enabled = @enabled
WHERE id = @id
RETURNING *;

-- name: DeleteAlertRule :exec
DELETE FROM alert_rules
WHERE id = $1;

-- name: ListServersWithAlertRules :many
-- The servers the alert engine looks at. One without an agent has nothing to look at.
SELECT s.id
FROM servers s
WHERE s.status <> 'pending' AND EXISTS (SELECT 1 FROM alert_rules r WHERE r.server_id = s.id AND r.enabled)
ORDER BY s.id;
