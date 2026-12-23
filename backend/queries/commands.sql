-- name: TimeoutServerCommands :many
-- Ends every unfinished command of a server.
UPDATE commands c
SET status = 'timeout', finished_at = @now::timestamptz
FROM services s
WHERE s.id = c.service_id AND c.server_id = @server_id AND c.status IN ('queued', 'sent', 'acked')
RETURNING c.id, c.service_id, c.requested_by, c.action, s.name AS service_name;
