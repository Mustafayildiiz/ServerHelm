-- An invite is usable while it is not revoked, not expired and has uses left.

-- name: CreateInvite :one
INSERT INTO invite_links (server_id, role_id, code_hash, expires_at, max_uses, created_by, created_at)
VALUES (@server_id, (SELECT r.id FROM roles r WHERE r.name = @role), @code_hash, @expires_at, @max_uses, @created_by, @created_at)
RETURNING id;

-- name: ListUsableInvites :many
-- Newest first. Without id it returns every usable invite of the server.
SELECT il.id, r.name AS role, il.expires_at, il.max_uses, il.used_count, il.created_by, u.display_name AS created_by_name, il.created_at
FROM invite_links il
JOIN roles r ON r.id = il.role_id
JOIN users u ON u.id = il.created_by
WHERE il.server_id = @server_id
  AND (sqlc.narg(id)::uuid IS NULL OR il.id = sqlc.narg(id))
  AND il.revoked_at IS NULL AND il.expires_at > @now::timestamptz AND il.used_count < il.max_uses
ORDER BY il.created_at DESC, il.id;

-- name: GetInviteByCode :one
SELECT il.id, il.server_id, s.name AS server_name, r.name AS role, il.expires_at, il.max_uses, il.used_count, il.revoked_at,
       il.created_by, u.display_name AS created_by_name
FROM invite_links il
JOIN servers s ON s.id = il.server_id
JOIN roles r ON r.id = il.role_id
JOIN users u ON u.id = il.created_by
WHERE il.code_hash = $1;

-- name: LockInvite :one
-- Lock the server first.
SELECT il.id, r.name AS role, il.expires_at, il.max_uses, il.used_count, il.revoked_at, il.created_by
FROM invite_links il
JOIN roles r ON r.id = il.role_id
WHERE il.id = @id AND il.server_id = @server_id
FOR UPDATE OF il;

-- name: UseInvite :exec
UPDATE invite_links
SET used_count = used_count + 1
WHERE id = $1;

-- name: RevokeInvites :many
-- Revokes usable invites of a server: the one with id, or those made by created_by,
-- of these only the ones for roles if it is given.
UPDATE invite_links il
SET revoked_at = @now::timestamptz
FROM roles r
WHERE r.id = il.role_id AND il.server_id = @server_id
  AND (il.id = sqlc.narg(id)::uuid OR il.created_by = sqlc.narg(created_by)::uuid)
  AND (sqlc.narg(roles)::text[] IS NULL OR r.name = ANY(sqlc.narg(roles)::text[]))
  AND il.revoked_at IS NULL AND il.expires_at > @now::timestamptz AND il.used_count < il.max_uses
RETURNING il.id, r.name AS role, il.used_count, il.max_uses;
