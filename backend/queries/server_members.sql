-- name: CreateServerMember :exec
INSERT INTO server_members (server_id, user_id, role_id, invited_by, created_at)
VALUES (@server_id, @user_id, (SELECT r.id FROM roles r WHERE r.name = @role), @invited_by, @created_at);
