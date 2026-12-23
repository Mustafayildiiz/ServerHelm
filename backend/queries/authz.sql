-- name: ListMemberships :many
-- Only the Authorizer reads this. Without server_id it returns every server of the user.
SELECT sm.id, sm.server_id, r.name AS role,
       ARRAY(
           SELECT p.code
           FROM role_permissions rp
           JOIN permissions p ON p.id = rp.permission_id
           WHERE rp.role_id = sm.role_id
       )::text[] AS permissions
FROM server_members sm
JOIN roles r ON r.id = sm.role_id
WHERE sm.user_id = @user_id
  AND (sqlc.narg(server_id)::uuid IS NULL OR sm.server_id = sqlc.narg(server_id));

-- name: ListServiceGrants :many
-- Only the Authorizer reads this. A service without a grant row returns all flags
-- false; a service of another server returns no row.
SELECT s.id AS service_id,
       coalesce(sp.can_start, false) AS can_start,
       coalesce(sp.can_stop, false) AS can_stop,
       coalesce(sp.can_restart, false) AS can_restart,
       coalesce(sp.can_logs, false) AS can_logs
FROM services s
LEFT JOIN service_permissions sp ON sp.service_id = s.id AND sp.server_member_id = @server_member_id
WHERE s.server_id = @server_id AND s.id = ANY(@service_ids::uuid[]);
