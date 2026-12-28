-- name: ListRoles :many
SELECT id, name, description
FROM roles
ORDER BY id;

-- name: ListPermissions :many
SELECT id, code, description
FROM permissions
ORDER BY code;

-- name: ListRolePermissionMatrix :many
-- What each preset switches on, and for the owner everything.
SELECT r.name AS role_name, p.code AS permission_code
FROM roles r
JOIN role_permissions rp ON rp.role_id = r.id
JOIN permissions p ON p.id = rp.permission_id
ORDER BY r.name, p.code;
