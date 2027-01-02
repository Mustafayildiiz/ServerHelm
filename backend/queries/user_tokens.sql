-- name: CreateUserToken :exec
INSERT INTO user_tokens (user_id, purpose, token_hash, expires_at, created_at)
VALUES (@user_id, @purpose, @token_hash, @expires_at, @created_at);

-- name: InvalidateUserTokens :exec
UPDATE user_tokens
SET used_at = @now::timestamptz
WHERE user_id = @user_id AND purpose = @purpose AND used_at IS NULL;

-- name: GetActiveUserToken :one
SELECT id, user_id, purpose, token_hash, attempts, expires_at, used_at, created_at
FROM user_tokens
WHERE user_id = $1 AND purpose = $2 AND used_at IS NULL
ORDER BY created_at DESC
LIMIT 1;

-- name: GetUserTokenByHash :one
SELECT id, user_id, purpose, token_hash, attempts, expires_at, used_at, created_at
FROM user_tokens
WHERE purpose = $1 AND token_hash = $2;

-- name: IncrementUserTokenAttempts :exec
UPDATE user_tokens
SET attempts = attempts + 1
WHERE id = $1;

-- name: DeleteUserTokens :exec
DELETE FROM user_tokens
WHERE user_id = $1;
