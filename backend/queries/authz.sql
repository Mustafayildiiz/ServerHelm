-- name: ListMemberships :many
-- Only the Authorizer reads this. Without server_id it returns every server of the user.
-- The owner has no permission rows; the Authorizer knows that they may do everything.
SELECT sm.id, sm.server_id, r.name AS role,
       ARRAY(
           SELECT p.code
           FROM member_permissions mp
           JOIN permissions p ON p.id = mp.permission_id
           WHERE mp.server_member_id = sm.id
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

-- name: ListMemberGrants :many
-- Only the Authorizer reads this: everything the members of a server were given.
-- Without user_id it returns every member.
SELECT sm.user_id, r.name AS role,
       ARRAY(
           SELECT p.code
           FROM member_permissions mp
           JOIN permissions p ON p.id = mp.permission_id
           WHERE mp.server_member_id = sm.id
       )::text[] AS permissions,
       ARRAY(SELECT sp.service_id FROM service_permissions sp WHERE sp.server_member_id = sm.id AND sp.can_start)::uuid[] AS start_services,
       ARRAY(SELECT sp.service_id FROM service_permissions sp WHERE sp.server_member_id = sm.id AND sp.can_stop)::uuid[] AS stop_services,
       ARRAY(SELECT sp.service_id FROM service_permissions sp WHERE sp.server_member_id = sm.id AND sp.can_restart)::uuid[] AS restart_services,
       ARRAY(SELECT sp.service_id FROM service_permissions sp WHERE sp.server_member_id = sm.id AND sp.can_logs)::uuid[] AS logs_services
FROM server_members sm
JOIN roles r ON r.id = sm.role_id
WHERE sm.server_id = @server_id
  AND (sqlc.narg(user_id)::uuid IS NULL OR sm.user_id = sqlc.narg(user_id));
