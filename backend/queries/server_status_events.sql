-- name: CreateServerStatusEvent :exec
INSERT INTO server_status_events (server_id, status, occurred_at)
VALUES (@server_id, @status, @occurred_at);
