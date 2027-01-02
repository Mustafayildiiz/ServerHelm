-- name: CreateServerMember :one
-- The caller also stores what the member may do.
INSERT INTO server_members (server_id, user_id, role_id, invited_by, created_at)
VALUES (@server_id, @user_id, (SELECT r.id FROM roles r WHERE r.name = @role), @invited_by, @created_at)
RETURNING id;

-- name: ListServerMembers :many
-- Highest role first, then in the order they joined. Without user_id it returns every member.
SELECT sm.id, sm.user_id, u.display_name, u.email, r.name AS role, sm.created_at AS joined_at
FROM server_members sm
JOIN users u ON u.id = sm.user_id
JOIN roles r ON r.id = sm.role_id
WHERE sm.server_id = @server_id
  AND (sqlc.narg(user_id)::uuid IS NULL OR sm.user_id = sqlc.narg(user_id))
ORDER BY sm.role_id, sm.created_at, sm.id;

-- name: SetServerMemberRole :exec
UPDATE server_members sm
SET role_id = r.id
FROM roles r
WHERE sm.id = @id AND r.name = @role;

-- name: DeleteServerMember :exec
-- Takes the member's permissions along.
DELETE FROM server_members
WHERE id = $1;

-- name: ListUserMemberships :many
-- In the order in which the servers have to be locked.
SELECT sm.id, sm.server_id, r.name AS role
FROM server_members sm
JOIN roles r ON r.id = sm.role_id
WHERE sm.user_id = $1
ORDER BY sm.server_id;
