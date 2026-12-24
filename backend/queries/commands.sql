-- name: CreateCommand :one
-- Returns no row when the user already gave a command with this key.
INSERT INTO commands (server_id, service_id, requested_by, action, args, idempotency_key, created_at, expires_at)
VALUES (@server_id, @service_id, @requested_by, @action, @args, @idempotency_key, @created_at, @expires_at)
ON CONFLICT (requested_by, idempotency_key) DO NOTHING
RETURNING id;

-- name: FindRepeatedCommand :one
-- The command a user gave with this key, and whether it asked for the same thing.
SELECT id, (service_id = @service_id AND action = @action AND args = @args)::boolean AS same_request
FROM commands
WHERE requested_by = @requested_by AND idempotency_key = @idempotency_key;

-- name: HasActiveCommand :one
-- Reading logs does not keep anyone from starting or stopping the service.
SELECT EXISTS (
    SELECT 1 FROM commands
    WHERE service_id = @service_id AND action <> 'logs_tail' AND status IN ('queued', 'sent', 'acked')
);

-- name: GetCommandOrigin :one
SELECT server_id, requested_by
FROM commands
WHERE id = $1;

-- name: ListCommands :many
-- Newest first. Every filter but the server is optional. Callers must drop the output
-- for users who may not read the logs of the service.
SELECT c.id, c.server_id, c.service_id, s.name AS service_name, c.action, c.args, c.status,
       c.requested_by, u.display_name AS requested_by_name,
       c.created_at, c.sent_at, c.acked_at, c.finished_at, c.expires_at,
       r.success, r.message, r.output
FROM commands c
JOIN services s ON s.id = c.service_id
JOIN users u ON u.id = c.requested_by
LEFT JOIN command_results r ON r.command_id = c.id
WHERE c.server_id = @server_id
  AND (sqlc.narg(id)::uuid IS NULL OR c.id = sqlc.narg(id))
  AND (sqlc.narg(requested_by)::uuid IS NULL OR c.requested_by = sqlc.narg(requested_by))
  AND (sqlc.narg(service_id)::uuid IS NULL OR c.service_id = sqlc.narg(service_id))
  AND (coalesce(cardinality(@statuses::text[]), 0) = 0 OR c.status = ANY(@statuses::text[]))
  AND (sqlc.narg(created_from)::timestamptz IS NULL OR c.created_at >= sqlc.narg(created_from))
  AND (sqlc.narg(created_before)::timestamptz IS NULL OR c.created_at < sqlc.narg(created_before))
  AND (sqlc.narg(cursor_time)::timestamptz IS NULL
       OR (c.created_at, c.id) < (sqlc.narg(cursor_time)::timestamptz, sqlc.narg(cursor_id)::uuid))
ORDER BY c.created_at DESC, c.id DESC
LIMIT @max_rows;

-- name: DeliverCommands :many
-- Hands out the oldest commands. No command is ever handed out again, not even when
-- the response is lost.
WITH delivered AS (
    UPDATE commands
    SET status = 'sent', sent_at = @now::timestamptz
    WHERE status = 'queued' AND id IN (
        SELECT c.id FROM commands c
        WHERE c.server_id = @server_id AND c.status = 'queued' AND c.expires_at > @now
        ORDER BY c.created_at, c.id
        LIMIT @max_rows)
    RETURNING id, service_id, action, args, created_at, expires_at
)
SELECT d.id, d.action, s.external_ref, d.args, d.expires_at
FROM delivered d
JOIN services s ON s.id = d.service_id
ORDER BY d.created_at, d.id;

-- name: AckCommand :one
-- Returns no row unless the command is waiting for this and still valid. That and the
-- status condition of every other update keep a command from running twice.
UPDATE commands
SET status = 'acked', acked_at = @now::timestamptz
WHERE id = @id AND server_id = @server_id AND status = 'sent' AND expires_at > @now
RETURNING service_id, action;

-- name: GetCommandStatus :one
SELECT status
FROM commands
WHERE id = @id AND server_id = @server_id;

-- name: GetLastStopStatus :one
-- The status of the last stop that an agent acknowledged or that timed out, or '' if there
-- is none. One that is still waiting or was rejected has not touched the service.
SELECT coalesce((
    SELECT c.status FROM commands c
    WHERE c.service_id = @service_id AND c.action = 'stop' AND (c.acked_at IS NOT NULL OR c.status = 'timeout')
    ORDER BY c.created_at DESC, c.id DESC LIMIT 1), '')::text;

-- name: FinishCommand :one
-- Returns no row when the command is not in from_status.
UPDATE commands c
SET status = @status, finished_at = @now::timestamptz
FROM services s
WHERE s.id = c.service_id AND c.id = @id AND c.server_id = @server_id AND c.status = @from_status
RETURNING c.id, c.service_id, c.requested_by, c.action, s.name AS service_name;

-- name: CreateCommandResult :exec
INSERT INTO command_results (command_id, success, message, output, finished_at)
VALUES (@command_id, @success, @message, @output, @finished_at);

-- name: ListServersWithOverdueCommands :many
SELECT DISTINCT server_id
FROM commands
WHERE (status IN ('queued', 'sent') AND expires_at <= @now::timestamptz)
   OR (status = 'acked' AND acked_at <= @acked_before::timestamptz);

-- name: TimeoutCommands :many
-- Ends the unfinished commands of a server whose time is over, or all of them.
UPDATE commands c
SET status = 'timeout', finished_at = @now::timestamptz
FROM services s
WHERE s.id = c.service_id AND c.server_id = @server_id AND c.status IN ('queued', 'sent', 'acked')
  AND (@all_unfinished::boolean
       OR CASE c.status WHEN 'acked' THEN c.acked_at <= @acked_before::timestamptz ELSE c.expires_at <= @now END)
RETURNING c.id, c.service_id, c.requested_by, c.action, s.name AS service_name;

-- name: CountCommandsPerDay :many
-- Reading logs does not count. Days without commands are left out.
SELECT to_char(created_at AT TIME ZONE @timezone::text, 'YYYY-MM-DD') AS day,
       count(*) AS total,
       count(*) FILTER (WHERE status = 'succeeded') AS succeeded,
       count(*) FILTER (WHERE status IN ('failed', 'rejected', 'timeout')) AS failed
FROM commands
WHERE server_id = @server_id AND action <> 'logs_tail' AND created_at BETWEEN @since AND @until
GROUP BY day;
