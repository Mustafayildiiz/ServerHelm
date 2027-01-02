-- name: GetUserByID :one
SELECT id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at
FROM users
WHERE id = $1;

-- name: GetUserByEmail :one
SELECT id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at
FROM users
WHERE email = lower($1);

-- name: LockUser :one
-- Serializes session and credential changes for one user.
SELECT id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at
FROM users
WHERE id = $1
FOR NO KEY UPDATE;

-- name: CreateUser :one
INSERT INTO users (email, password_hash, display_name, created_at, last_login_at)
VALUES (@email, @password_hash, @display_name, @now, @now)
RETURNING id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at;

-- name: SetUserLastLogin :one
UPDATE users
SET last_login_at = @now
WHERE id = @id
RETURNING id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at;

-- name: SetUserDisplayName :one
-- Changes no row when the account was deleted meanwhile.
UPDATE users
SET display_name = @display_name
WHERE id = @id AND status = 'active'
RETURNING id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at;

-- name: SetUserEmail :one
UPDATE users
SET email = @email
WHERE id = @id
RETURNING id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at;

-- name: SetUserEmailVerified :one
UPDATE users
SET email_verified_at = coalesce(email_verified_at, @now)
WHERE id = @id
RETURNING id, email, password_hash, display_name, status, email_verified_at, created_at, last_login_at;

-- name: SetUserPassword :exec
UPDATE users
SET password_hash = @password_hash
WHERE id = @id;

-- name: AnonymizeUser :exec
-- What is left of a deleted account: a row that the history of other people's servers
-- refers to.
UPDATE users
SET status = 'disabled', display_name = @display_name, email = @email, password_hash = @password_hash,
    email_verified_at = NULL, last_login_at = NULL
WHERE id = @id;

-- name: CountOwnedServers :one
SELECT count(*)
FROM servers
WHERE owner_id = $1;
