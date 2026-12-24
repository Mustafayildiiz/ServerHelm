-- name: CreateAlert :one
INSERT INTO alerts (rule_id, server_id, service_id, metric, severity, threshold, value, title, opened_at)
VALUES (@rule_id::uuid, @server_id, @service_id, @metric, @severity, @threshold, @value, @title, @opened_at)
RETURNING id;

-- name: ListActiveAlerts :many
-- The alerts whose condition still holds, also those that somebody has resolved.
SELECT id, rule_id::uuid AS rule_id, service_id, opened_at
FROM alerts
WHERE server_id = $1 AND condition_cleared_at IS NULL AND rule_id IS NOT NULL;

-- name: ClearAlerts :exec
-- Ends the condition of one alert, of all alerts of a rule, or of a whole server. That
-- resolves an alert unless somebody has done it already.
UPDATE alerts
SET status = 'resolved', resolved_at = coalesce(resolved_at, @now::timestamptz), condition_cleared_at = @now
WHERE server_id = @server_id AND condition_cleared_at IS NULL
  AND (sqlc.narg(id)::uuid IS NULL OR id = sqlc.narg(id))
  AND (sqlc.narg(rule_id)::uuid IS NULL OR rule_id = sqlc.narg(rule_id));

-- name: GetAlertServer :one
SELECT server_id
FROM alerts
WHERE id = $1;

-- name: ListAlerts :many
-- Newest first. Callers pass only the servers the Authorizer allowed.
SELECT a.id, a.server_id, sv.name AS server_name, a.service_id, s.name AS service_name, a.rule_id, a.metric, a.severity,
       a.threshold, a.value, a.title, a.status, a.opened_at,
       a.acknowledged_by, au.display_name AS acknowledged_by_name, a.acknowledged_at,
       a.resolved_by, ru.display_name AS resolved_by_name, a.resolved_at
FROM alerts a
JOIN servers sv ON sv.id = a.server_id
LEFT JOIN services s ON s.id = a.service_id
LEFT JOIN users au ON au.id = a.acknowledged_by
LEFT JOIN users ru ON ru.id = a.resolved_by
WHERE a.server_id = ANY(@server_ids::uuid[])
  AND (sqlc.narg(id)::uuid IS NULL OR a.id = sqlc.narg(id))
  AND (coalesce(cardinality(@statuses::text[]), 0) = 0 OR a.status = ANY(@statuses::text[]))
  AND (sqlc.narg(cursor_time)::timestamptz IS NULL
       OR (a.opened_at, a.id) < (sqlc.narg(cursor_time)::timestamptz, sqlc.narg(cursor_id)::uuid))
ORDER BY a.opened_at DESC, a.id DESC
LIMIT @max_rows;

-- name: AcknowledgeAlert :exec
UPDATE alerts
SET status = 'acknowledged', acknowledged_by = @user_id::uuid, acknowledged_at = @now::timestamptz
WHERE id = @id AND status = 'open';

-- name: ResolveAlert :exec
-- The condition may still hold. Until it ends, condition_cleared_at stays empty, which
-- keeps the same alert from opening again.
UPDATE alerts
SET status = 'resolved', resolved_by = @user_id::uuid, resolved_at = @now::timestamptz
WHERE id = @id AND status IN ('open', 'acknowledged');

-- name: ListAlertSamples :many
-- The samples after since, newest first, but at least the last two there are.
SELECT m.ts, m.cpu_pct, m.mem_pct, m.disk_pct, m.temp_c
FROM metric_samples m
WHERE m.server_id = @server_id
  AND (m.ts > @since
       OR m.ts IN (SELECT l.ts FROM metric_samples l WHERE l.server_id = @server_id ORDER BY l.ts DESC LIMIT 2))
ORDER BY m.ts DESC;

-- name: ListServiceConditions :many
-- What the service_down rules need to know. last_up_at is the last moment at which the
-- service ran; one that never ran is left out. unchanged_since is when the service went
-- down, but not before the last command that changed it, because its new state is
-- reported a little later than the end of the command, and not before the server came
-- online, because until then its state was out of date.
SELECT s.id, s.name, s.status, s.stop_expected, up.at AS last_up_at,
       greatest(up.at, down.at, changed.at, back.at)::timestamptz AS unchanged_since,
       coalesce(changed.unfinished, false)::boolean AS changing
FROM services s
JOIN LATERAL (
    SELECT e.occurred_at AS at FROM service_events e
    WHERE e.service_id = s.id AND (e.to_status IN ('running', 'unhealthy') OR e.from_status IN ('running', 'unhealthy'))
    ORDER BY e.occurred_at DESC LIMIT 1
) up ON true
LEFT JOIN LATERAL (
    SELECT e.occurred_at AS at FROM service_events e
    WHERE e.service_id = s.id AND e.to_status IN ('stopped', 'missing') AND coalesce(e.from_status, '') NOT IN ('stopped', 'missing')
    ORDER BY e.occurred_at DESC LIMIT 1
) down ON true
LEFT JOIN LATERAL (
    SELECT max(greatest(c.acked_at, c.finished_at)) FILTER (WHERE c.acked_at IS NOT NULL) AS at,
           bool_or(c.status IN ('sent', 'acked')) AS unfinished
    FROM commands c
    WHERE c.service_id = s.id AND c.action <> 'logs_tail'
) changed ON true
LEFT JOIN LATERAL (
    SELECT max(b.occurred_at) AS at FROM server_status_events b
    WHERE b.server_id = s.server_id AND b.status = 'online'
) back ON true
WHERE s.server_id = $1
ORDER BY s.name, s.id;

-- name: CountAlerts :one
-- The alerts opened in a period, and how many of these are resolved by now.
SELECT count(*) AS opened, count(*) FILTER (WHERE status = 'resolved') AS resolved
FROM alerts
WHERE server_id = @server_id AND opened_at BETWEEN @since AND @until;
