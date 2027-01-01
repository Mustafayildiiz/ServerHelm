-- name: CreateAgent :exec
-- An agent has no server until its pairing code is accepted.
INSERT INTO agents (pairing_code_hash, pairing_secret_hash, pairing_expires_at, version, created_at)
VALUES (@pairing_code_hash::text, @pairing_secret_hash, @pairing_expires_at, @version, @created_at);

-- name: GetAgentByPairingSecret :one
SELECT id, server_id, token_hash, pairing_code_hash, pairing_secret_hash, pairing_expires_at, paired_at, version, last_heartbeat_at, revoked_at, created_at, terminal_token_hash, terminal_enabled_at, terminal_last_seen_at
FROM agents
WHERE pairing_secret_hash = $1;

-- name: GetAgentByToken :one
SELECT id, server_id, token_hash, pairing_code_hash, pairing_secret_hash, pairing_expires_at, paired_at, version, last_heartbeat_at, revoked_at, created_at, terminal_token_hash, terminal_enabled_at, terminal_last_seen_at
FROM agents
WHERE token_hash = @token_hash::text;

-- name: DeliverAgentToken :one
-- Succeeds once per agent, also under concurrent requests. The server name comes
-- from the same statement, because a later failure would lose the key.
UPDATE agents a
SET token_hash = @token_hash::text
FROM servers s
WHERE a.id = @id AND s.id = a.server_id AND a.token_hash IS NULL AND a.revoked_at IS NULL
RETURNING s.name AS server_name;

-- name: PairAgent :one
-- Uses up the code. Lock the server first.
UPDATE agents
SET server_id = @server_id::uuid, paired_at = @now::timestamptz, pairing_code_hash = NULL
WHERE pairing_code_hash = @pairing_code_hash::text AND server_id IS NULL AND revoked_at IS NULL
  AND pairing_expires_at > @now::timestamptz
RETURNING id;

-- name: HasActiveAgent :one
SELECT EXISTS (SELECT 1 FROM agents WHERE server_id = @server_id::uuid AND revoked_at IS NULL);

-- name: RevokeUndeliveredAgent :exec
-- Matches an agent that was paired but never received its key.
UPDATE agents
SET revoked_at = @now::timestamptz
WHERE server_id = @server_id::uuid AND revoked_at IS NULL AND token_hash IS NULL;

-- name: RevokeActiveAgent :one
UPDATE agents
SET revoked_at = @now::timestamptz
WHERE server_id = @server_id::uuid AND revoked_at IS NULL
RETURNING id;

-- name: IsAgentActive :one
SELECT EXISTS (SELECT 1 FROM agents WHERE id = @id AND revoked_at IS NULL);

-- name: SetAgentHeartbeat :exec
UPDATE agents
SET version = @version, last_heartbeat_at = @now::timestamptz
WHERE id = @id;
