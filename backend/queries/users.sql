-- name: GetUserByID :one
SELECT id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at
FROM users
WHERE id = $1;

-- name: GetUserByEmail :one
SELECT id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at
FROM users
WHERE email = lower($1);
