-- name: CreateRefreshToken :exec
INSERT INTO refresh_tokens (user_id, family_id, token_hash, device_label, expires_at, created_at)
VALUES (@user_id, @family_id, @token_hash, @device_label, @expires_at, @created_at);

-- name: GetRefreshTokenByHash :one
SELECT id, user_id, family_id, token_hash, device_label, expires_at, revoked_at, created_at
FROM refresh_tokens
WHERE token_hash = $1;

-- name: RevokeRefreshToken :exec
UPDATE refresh_tokens
SET revoked_at = @now::timestamptz
WHERE id = @id AND revoked_at IS NULL;

-- name: RevokeRefreshFamily :exec
UPDATE refresh_tokens
SET revoked_at = @now::timestamptz
WHERE family_id = @family_id AND revoked_at IS NULL;

-- name: RevokeOtherRefreshFamilies :exec
UPDATE refresh_tokens
SET revoked_at = @now::timestamptz
WHERE user_id = @user_id AND family_id <> @keep_family_id AND revoked_at IS NULL;

-- name: RevokeAllRefreshTokens :exec
UPDATE refresh_tokens
SET revoked_at = @now::timestamptz
WHERE user_id = @user_id AND revoked_at IS NULL;

-- name: DeleteUserRefreshTokens :exec
DELETE FROM refresh_tokens
WHERE user_id = $1;
