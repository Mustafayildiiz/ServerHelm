-- name: CreateServer :one
INSERT INTO servers (name, description, owner_id, created_at)
VALUES (@name, @description, @owner_id, @created_at)
RETURNING id, name, description, owner_id, status, last_seen_at, booted_at, os_info, created_at, system_info;

-- name: ListServerDetails :many
-- Callers pass only ids the Authorizer allowed. The name search ignores case and
-- treats the four Turkish i letters as one, which lower() alone does not.
SELECT s.id, s.name, s.description, s.status, s.last_seen_at, s.booted_at, s.os_info, s.system_info, s.created_at,
       a.version AS agent_version, (a.token_hash IS NOT NULL)::boolean AS agent_paired,
       (a.terminal_token_hash IS NOT NULL)::boolean AS terminal_enabled, a.terminal_last_seen_at,
       (SELECT count(*) FROM alerts al WHERE al.server_id = s.id AND al.status IN ('open', 'acknowledged')) AS open_alert_count,
       (SELECT count(*) FROM services sv WHERE sv.server_id = s.id AND sv.status <> 'missing') AS service_count,
       (SELECT count(*) FROM server_members sm WHERE sm.server_id = s.id) AS member_count,
       ms.ts AS metrics_ts, ms.cpu_pct, ms.mem_pct, ms.disk_pct, ms.temp_c, ms.net_rx_bps, ms.net_tx_bps
FROM servers s
LEFT JOIN agents a ON a.server_id = s.id AND a.revoked_at IS NULL
LEFT JOIN metric_samples ms ON ms.server_id = s.id
    AND ms.ts = (SELECT max(latest.ts) FROM metric_samples latest WHERE latest.server_id = s.id)
WHERE s.id = ANY(@ids::uuid[])
  AND (@name_query::text = ''
       OR strpos(lower(translate(s.name, 'İIı', 'iii')), lower(translate(@name_query, 'İIı', 'iii'))) > 0)
ORDER BY s.created_at DESC, s.id;

-- name: LockServer :one
-- Serializes changes to one server.
SELECT id, name, description, owner_id, status, last_seen_at, booted_at, os_info, created_at, system_info
FROM servers
WHERE id = $1
FOR UPDATE;

-- name: SetServerInfo :exec
UPDATE servers
SET name = @name, description = @description
WHERE id = @id;

-- name: DeleteServer :exec
DELETE FROM servers
WHERE id = $1;

-- name: SetServerStatus :exec
UPDATE servers
SET status = @status
WHERE id = @id;

-- name: SetServerHeartbeat :exec
UPDATE servers
SET status = 'online', last_seen_at = @now::timestamptz, booted_at = @booted_at, os_info = @os_info,
    system_info = @system_info
WHERE id = @id;

-- name: MarkSilentServersOffline :execrows
-- One statement, so that a heartbeat arriving meanwhile keeps its server online and
-- no change is left without its event.
WITH silent AS (
    UPDATE servers
    SET status = 'offline'
    WHERE status = 'online' AND last_seen_at < @last_seen_before::timestamptz
    RETURNING id, last_seen_at
)
INSERT INTO server_status_events (server_id, status, occurred_at)
SELECT silent.id, 'offline', silent.last_seen_at
FROM silent;
