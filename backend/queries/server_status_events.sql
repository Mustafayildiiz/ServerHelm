-- name: CreateServerStatusEvent :exec
INSERT INTO server_status_events (server_id, status, occurred_at)
VALUES (@server_id, @status, @occurred_at);

-- name: ListServerStatusEvents :many
-- The events of a period and the last one before it, which tells the state at its start.
-- A server that went silent after its only heartbeat has two events with the same time.
SELECT e.status, e.occurred_at
FROM server_status_events e
WHERE e.server_id = @server_id AND e.occurred_at <= @until
  AND e.occurred_at >= coalesce(
      (SELECT max(b.occurred_at) FROM server_status_events b WHERE b.server_id = @server_id AND b.occurred_at < @since), @since)
ORDER BY e.occurred_at, e.status DESC;
