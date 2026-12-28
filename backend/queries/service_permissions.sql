-- What a member may do on selected services. See member_permissions for all services.

-- name: ListServiceNames :many
SELECT id, name
FROM services
WHERE server_id = $1
ORDER BY name, id;

-- name: CreateServicePermission :exec
INSERT INTO service_permissions (server_member_id, service_id, can_start, can_stop, can_restart, can_logs)
VALUES (@server_member_id, @service_id, @can_start, @can_stop, @can_restart, @can_logs);

-- name: DeleteServicePermissions :exec
DELETE FROM service_permissions
WHERE server_member_id = $1;
