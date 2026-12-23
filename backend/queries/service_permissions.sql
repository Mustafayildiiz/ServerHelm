-- name: ListServicePermissions :many
-- Every service of the server. One without a row grants nothing.
SELECT s.id AS service_id, s.name AS service_name,
       coalesce(sp.can_start, false) AS can_start,
       coalesce(sp.can_stop, false) AS can_stop,
       coalesce(sp.can_restart, false) AS can_restart,
       coalesce(sp.can_logs, false) AS can_logs
FROM services s
LEFT JOIN service_permissions sp ON sp.service_id = s.id AND sp.server_member_id = @server_member_id
WHERE s.server_id = @server_id
ORDER BY s.name, s.id;

-- name: SetServicePermission :exec
INSERT INTO service_permissions (server_member_id, service_id, can_start, can_stop, can_restart, can_logs)
VALUES (@server_member_id, @service_id, @can_start, @can_stop, @can_restart, @can_logs)
ON CONFLICT (server_member_id, service_id) DO UPDATE
SET can_start = excluded.can_start, can_stop = excluded.can_stop, can_restart = excluded.can_restart, can_logs = excluded.can_logs;

-- name: DeleteServicePermissions :exec
DELETE FROM service_permissions
WHERE server_member_id = $1;
