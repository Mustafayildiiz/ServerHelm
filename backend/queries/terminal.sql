-- name: SetTerminalToken :execrows
UPDATE agents
SET terminal_token_hash = @token_hash::text, terminal_enabled_at = @now::timestamptz, terminal_last_seen_at = NULL
WHERE id = @id AND revoked_at IS NULL;

-- name: ClearTerminalToken :execrows
UPDATE agents
SET terminal_token_hash = NULL, terminal_enabled_at = NULL, terminal_last_seen_at = NULL
WHERE id = @id AND terminal_token_hash IS NOT NULL;

-- name: GetTerminalAgent :one
-- The key ends with the agent and with the server.
SELECT id, server_id::uuid AS server_id
FROM agents
WHERE terminal_token_hash = @token_hash::text AND revoked_at IS NULL AND server_id IS NOT NULL;

-- name: SetTerminalSeen :exec
UPDATE agents
SET terminal_last_seen_at = @now::timestamptz
WHERE id = @id;

-- name: GetTerminalServer :one
SELECT s.name, a.id AS agent_id, (a.terminal_token_hash IS NOT NULL)::boolean AS enabled, a.terminal_last_seen_at
FROM servers s
LEFT JOIN agents a ON a.server_id = s.id AND a.revoked_at IS NULL
WHERE s.id = @id;

-- name: MayKeepTerminal :one
-- Everything an open terminal depends on, except the permission.
SELECT (EXISTS (SELECT 1 FROM users u WHERE u.id = @user_id AND u.status <> 'disabled')
    AND EXISTS (SELECT 1 FROM refresh_tokens r
                WHERE r.family_id = @family_id AND r.revoked_at IS NULL AND r.expires_at > @now::timestamptz)
    AND EXISTS (SELECT 1 FROM agents a
                WHERE a.id = @agent_id AND a.revoked_at IS NULL AND a.terminal_token_hash IS NOT NULL))::boolean;
