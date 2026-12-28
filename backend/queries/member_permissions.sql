-- What a member may do on the whole server. The owner has no rows.

-- name: CreateMemberPermissions :exec
INSERT INTO member_permissions (server_member_id, permission_id)
SELECT @server_member_id, p.id
FROM permissions p
WHERE p.code = ANY(@codes::text[]);

-- name: DeleteMemberPermissions :exec
DELETE FROM member_permissions
WHERE server_member_id = $1;
