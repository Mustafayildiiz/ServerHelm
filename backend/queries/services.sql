-- name: GetService :one
SELECT id, server_id, name, status
FROM services
WHERE id = $1;

-- name: ListServices :many
-- Every filter but the server is optional. The name search works like the one in
-- ListServerDetails. The join finds at most one command per service, because a unique
-- index allows no second one.
SELECT s.id, s.server_id, s.name, s.kind, s.image, s.mem_limit_bytes, s.group_name, s.status, s.last_seen_at,
       c.id AS command_id, c.action AS command_action, c.status AS command_status
FROM services s
LEFT JOIN commands c ON c.service_id = s.id AND c.action <> 'logs_tail' AND c.status IN ('queued', 'sent', 'acked')
WHERE s.server_id = @server_id
  AND (sqlc.narg(id)::uuid IS NULL OR s.id = sqlc.narg(id))
  AND (@status::text = '' OR s.status = @status)
  AND (@kind::text = '' OR s.kind = @kind)
  AND (@name_query::text = ''
       OR strpos(lower(translate(s.name, 'İIı', 'iii')), lower(translate(@name_query, 'İIı', 'iii'))) > 0)
ORDER BY s.name, s.id;

-- name: ListServiceStates :many
SELECT id, external_ref, status, stop_expected
FROM services
WHERE server_id = $1;

-- name: SaveReportedService :one
INSERT INTO services (server_id, external_ref, name, kind, image, mem_limit_bytes, group_name, status, last_seen_at, created_at)
VALUES (@server_id, @external_ref, @name, @kind, @image, @mem_limit_bytes, @group_name, @status, @now::timestamptz, @now)
ON CONFLICT (server_id, external_ref) DO UPDATE
SET name = excluded.name, kind = excluded.kind, image = excluded.image, mem_limit_bytes = excluded.mem_limit_bytes,
    group_name = excluded.group_name, status = excluded.status, last_seen_at = excluded.last_seen_at
RETURNING id;

-- name: MarkServiceMissing :exec
-- last_seen_at stays, because the service was not seen.
UPDATE services
SET status = 'missing'
WHERE id = $1;

-- name: SetStopExpected :exec
UPDATE services
SET stop_expected = @stop_expected
WHERE id = @id;
