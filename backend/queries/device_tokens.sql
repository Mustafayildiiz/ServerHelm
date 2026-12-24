-- name: SaveDeviceToken :exec
-- A phone has one token. When somebody else signs in on it, it is theirs.
INSERT INTO device_tokens (user_id, fcm_token, platform, last_used_at, created_at)
VALUES (@user_id, @fcm_token, @platform, @now, @now)
ON CONFLICT (fcm_token) DO UPDATE
SET user_id = excluded.user_id, platform = excluded.platform, last_used_at = excluded.last_used_at;

-- name: DeleteUserDeviceToken :exec
DELETE FROM device_tokens
WHERE fcm_token = @fcm_token AND user_id = @user_id;

-- name: DeleteUserDeviceTokens :exec
DELETE FROM device_tokens
WHERE user_id = $1;

-- name: DeleteDeviceToken :exec
DELETE FROM device_tokens
WHERE fcm_token = $1;
