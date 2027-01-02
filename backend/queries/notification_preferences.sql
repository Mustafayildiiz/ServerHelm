-- name: ListNotificationPreferences :many
-- The general preference of a user, if it was ever saved, and those for the servers the
-- Authorizer allowed. The general one comes first.
SELECT p.server_id, s.name AS server_name, p.push_enabled, p.alert_kinds, p.quiet_start, p.quiet_end, p.timezone
FROM notification_preferences p
LEFT JOIN servers s ON s.id = p.server_id
WHERE p.user_id = @user_id AND (p.server_id IS NULL OR p.server_id = ANY(@server_ids::uuid[]))
ORDER BY p.server_id IS NOT NULL, s.name, s.id;

-- name: SaveNotificationPreference :exec
-- Without server_id this is the general preference.
INSERT INTO notification_preferences (user_id, server_id, push_enabled, alert_kinds, quiet_start, quiet_end, timezone)
VALUES (@user_id, @server_id, @push_enabled, @alert_kinds, @quiet_start, @quiet_end, @timezone)
ON CONFLICT (user_id, server_id) DO UPDATE
SET push_enabled = excluded.push_enabled, alert_kinds = excluded.alert_kinds, quiet_start = excluded.quiet_start,
    quiet_end = excluded.quiet_end, timezone = excluded.timezone;

-- name: DeleteServerNotificationPreference :exec
DELETE FROM notification_preferences
WHERE user_id = @user_id AND server_id = @server_id::uuid;

-- name: DeleteUserNotificationPreferences :exec
DELETE FROM notification_preferences
WHERE user_id = $1;
