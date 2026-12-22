-- name: DeleteUserDeviceToken :exec
DELETE FROM device_tokens
WHERE fcm_token = @fcm_token AND user_id = @user_id;
