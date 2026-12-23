-- name: CreateServerMember :exec
INSERT INTO server_members (server_id, user_id, role_id, invited_by, created_at)
VALUES (@server_id, @user_id, (SELECT r.id FROM roles r WHERE r.name = @role), @invited_by, @created_at);

-- name: ListServerMembers :many
-- Highest role first, then in the order they joined. Without user_id it returns every member.
SELECT sm.id, sm.user_id, u.display_name, u.email, r.name AS role, sm.created_at AS joined_at,
       (SELECT count(*) FROM service_permissions sp
        WHERE sp.server_member_id = sm.id AND (sp.can_start OR sp.can_stop OR sp.can_restart OR sp.can_logs)) AS permitted_service_count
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
-- Takes the member's service permissions along.
DELETE FROM server_members
WHERE id = $1;
