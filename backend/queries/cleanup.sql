-- One batch of each cleanup in docs/04-veritabani.md. SKIP LOCKED leaves rows that
-- somebody else is using for the next run. Waiting for them could deadlock, for example
-- with the deletion of a server.

-- name: DeleteOldMetricSamples :execrows
WITH expired AS (
    SELECT old.server_id, old.ts FROM metric_samples old
    WHERE old.ts <= @until
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM metric_samples m
USING expired
WHERE m.server_id = expired.server_id AND m.ts = expired.ts;

-- name: DeleteOldMetricRollups :execrows
WITH expired AS (
    SELECT old.server_id, old.bucket_start FROM metric_rollups old
    WHERE old.bucket_start <= @until
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM metric_rollups r
USING expired
WHERE r.server_id = expired.server_id AND r.bucket_start = expired.bucket_start;

-- name: DeleteOldServerStatusEvents :execrows
-- Keeps the newest event of every server, which tells its state since then.
WITH expired AS (
    SELECT old.id FROM server_status_events old
    WHERE old.occurred_at <= @until
      AND EXISTS (SELECT 1 FROM server_status_events later WHERE later.server_id = old.server_id AND later.occurred_at > old.occurred_at)
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM server_status_events e
USING expired
WHERE e.id = expired.id;

-- name: ClearOldCommandOutput :execrows
WITH expired AS (
    SELECT old.id FROM command_results old
    WHERE old.finished_at <= @until AND old.output IS NOT NULL
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
UPDATE command_results r
SET output = NULL
FROM expired
WHERE r.id = expired.id;

-- name: DeleteOldUserTokens :execrows
WITH expired AS (
    SELECT old.id FROM user_tokens old
    WHERE old.expires_at <= @until
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM user_tokens t
USING expired
WHERE t.id = expired.id;

-- name: DeleteOldRefreshTokens :execrows
-- A revoked token stays until it expires, too, because its reuse must be noticed.
WITH expired AS (
    SELECT old.id FROM refresh_tokens old
    WHERE old.expires_at <= @until
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM refresh_tokens t
USING expired
WHERE t.id = expired.id;

-- name: DeleteUnpairedAgents :execrows
WITH expired AS (
    SELECT old.id FROM agents old
    WHERE old.server_id IS NULL AND old.pairing_expires_at <= @until
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM agents a
USING expired
WHERE a.id = expired.id;

-- name: DeleteOldNotifications :execrows
WITH expired AS (
    SELECT old.id FROM notifications old
    WHERE old.created_at <= @until
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM notifications n
USING expired
WHERE n.id = expired.id;

-- name: ClearOldAuditIPs :execrows
WITH expired AS (
    SELECT old.id FROM audit_logs old
    WHERE old.created_at <= @until AND old.ip IS NOT NULL
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
UPDATE audit_logs l
SET ip = NULL
FROM expired
WHERE l.id = expired.id;

-- name: DeleteOldAuditLogs :execrows
-- The deletion of an account stays on record. It names nobody.
WITH expired AS (
    SELECT old.id FROM audit_logs old
    WHERE old.created_at <= @until AND old.action <> 'account.deleted'
    LIMIT @max_rows FOR UPDATE SKIP LOCKED
)
DELETE FROM audit_logs l
USING expired
WHERE l.id = expired.id;
