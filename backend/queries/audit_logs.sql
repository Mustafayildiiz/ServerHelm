-- name: CreateAuditLog :exec
INSERT INTO audit_logs (actor_user_id, server_id, action, result, target_type, target_id, ip, metadata, created_at)
VALUES (@actor_user_id, @server_id, @action, @result, @target_type, @target_id, @ip, @metadata, @created_at);

-- name: ListAuditLogs :many
-- Newest first. Every filter but the server is optional. The search looks into each name
-- on its own and compares like the one in ListServerDetails. The ip is left out on purpose.
SELECT l.id, l.actor_user_id, u.display_name AS actor_name, l.action, l.result, l.target_type, l.target_id, l.metadata, l.created_at
FROM audit_logs l
LEFT JOIN users u ON u.id = l.actor_user_id
WHERE l.server_id = @server_id::uuid
  AND (@result::text = '' OR l.result = @result)
  AND (@action::text = '' OR l.action = @action)
  AND (sqlc.narg(actor_user_id)::uuid IS NULL OR l.actor_user_id = sqlc.narg(actor_user_id))
  AND (sqlc.narg(created_from)::timestamptz IS NULL OR l.created_at >= sqlc.narg(created_from))
  AND (sqlc.narg(created_before)::timestamptz IS NULL OR l.created_at < sqlc.narg(created_before))
  AND (@name_query::text = '' OR EXISTS (
       SELECT 1
       FROM unnest(ARRAY[u.display_name, l.metadata->>'name', l.metadata->>'service_name', l.metadata->>'member_name', l.metadata->>'title']) AS named(name)
       WHERE strpos(lower(translate(named.name, 'İIı', 'iii')), lower(translate(@name_query, 'İIı', 'iii'))) > 0))
  AND (sqlc.narg(cursor_time)::timestamptz IS NULL
       OR (l.created_at, l.id) < (sqlc.narg(cursor_time)::timestamptz, sqlc.narg(cursor_id)::uuid))
ORDER BY l.created_at DESC, l.id DESC
LIMIT @max_rows;

-- name: CountDeniedCommands :one
-- Reading logs does not count.
SELECT count(*)
FROM audit_logs
WHERE server_id = @server_id::uuid AND action = 'command.denied' AND metadata->>'action' <> 'logs_tail'
  AND created_at BETWEEN @since AND @until;

-- name: DeleteServerlessAuditLogs :exec
-- What a user did to their account and to servers that are gone.
DELETE FROM audit_logs
WHERE actor_user_id = @user_id::uuid AND server_id IS NULL;

-- name: ClearAuditIPs :exec
UPDATE audit_logs
SET ip = NULL
WHERE actor_user_id = @user_id::uuid AND ip IS NOT NULL;

-- name: ReplaceAuditMemberName :exec
-- Old service_permission.updated records do not say who the member is, only their name.
UPDATE audit_logs
SET metadata = jsonb_set(metadata, '{member_name}', to_jsonb(@new_name::text))
WHERE metadata->>'member_name' IS NOT NULL
  AND ((target_type = 'member' AND target_id = @user_id::uuid)
       OR (action = 'service_permission.updated' AND metadata->>'member_name' = @old_name::text));
