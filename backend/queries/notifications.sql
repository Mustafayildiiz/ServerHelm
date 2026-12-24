-- name: ListAlertRecipients :many
-- The members of a server with the preference that counts for it: their own one for this
-- server, or else their general one. Without either, has_preference is false.
SELECT sm.user_id, (p.id IS NOT NULL)::boolean AS has_preference,
       coalesce(p.push_enabled, true) AS push_enabled, coalesce(p.alert_kinds, '{}') AS alert_kinds,
       p.quiet_start, p.quiet_end, coalesce(p.timezone, '') AS timezone
FROM server_members sm
JOIN users u ON u.id = sm.user_id
LEFT JOIN notification_preferences p ON p.id = (
    SELECT np.id FROM notification_preferences np
    WHERE np.user_id = sm.user_id AND (np.server_id = sm.server_id OR np.server_id IS NULL)
    ORDER BY np.server_id NULLS LAST LIMIT 1)
WHERE sm.server_id = $1 AND u.status = 'active'
ORDER BY sm.user_id;

-- name: CreateNotification :exec
INSERT INTO notifications (user_id, alert_id, title, body, push_status, created_at)
VALUES (@user_id, @alert_id::uuid, @title, @body, @push_status, @created_at);

-- name: ListNotifications :many
-- Newest first. server_ids are the servers the Authorizer allowed: the alerts of a
-- server are not for somebody who has left it.
SELECT n.id, n.alert_id, n.title, n.body, n.read_at, n.created_at
FROM notifications n
LEFT JOIN alerts a ON a.id = n.alert_id
WHERE n.user_id = @user_id AND (n.alert_id IS NULL OR a.server_id = ANY(@server_ids::uuid[]))
  AND (sqlc.narg(cursor_time)::timestamptz IS NULL
       OR (n.created_at, n.id) < (sqlc.narg(cursor_time)::timestamptz, sqlc.narg(cursor_id)::uuid))
ORDER BY n.created_at DESC, n.id DESC
LIMIT @max_rows;

-- name: CountUnreadNotifications :one
SELECT count(*)
FROM notifications n
LEFT JOIN alerts a ON a.id = n.alert_id
WHERE n.user_id = @user_id AND n.read_at IS NULL AND (n.alert_id IS NULL OR a.server_id = ANY(@server_ids::uuid[]));

-- name: MarkNotificationRead :execrows
-- Changes no row when the user has no such notification. The first time counts.
UPDATE notifications n
SET read_at = coalesce(n.read_at, @now::timestamptz)
WHERE n.id = @id AND n.user_id = @user_id
  AND (n.alert_id IS NULL OR n.alert_id IN (SELECT a.id FROM alerts a WHERE a.server_id = ANY(@server_ids::uuid[])));

-- name: MarkAllNotificationsRead :exec
UPDATE notifications
SET read_at = @now::timestamptz
WHERE user_id = @user_id AND read_at IS NULL;

-- name: SkipOldPushes :exec
UPDATE notifications
SET push_status = 'skipped'
WHERE push_status = 'pending' AND created_at < @created_before;

-- name: ListPendingPushes :many
SELECT id, push_attempts
FROM notifications
WHERE push_status = 'pending' AND push_attempts < @max_attempts::int
ORDER BY created_at, id;

-- name: ListPushTargets :many
-- The devices a notification goes to. There are none when its alert is gone or its user
-- may not see it any more.
SELECT d.fcm_token, a.id AS alert_id, a.server_id, n.title, n.body
FROM notifications n
JOIN alerts a ON a.id = n.alert_id
JOIN server_members sm ON sm.server_id = a.server_id AND sm.user_id = n.user_id
JOIN users u ON u.id = n.user_id AND u.status = 'active'
JOIN device_tokens d ON d.user_id = n.user_id
WHERE n.id = $1
ORDER BY d.id;

-- name: ClaimPush :execrows
-- Counts a try before it is made. Of several senders that saw the same number of tries
-- only one changes the row, and only that one may send.
UPDATE notifications
SET push_attempts = push_attempts + 1
WHERE id = @id AND push_status = 'pending' AND push_attempts = @attempts;

-- name: SetPushStatus :exec
UPDATE notifications
SET push_status = @push_status
WHERE id = @id AND push_status = 'pending';
