-- name: DeleteServerNotificationPreference :exec
DELETE FROM notification_preferences
WHERE user_id = @user_id AND server_id = @server_id::uuid;
