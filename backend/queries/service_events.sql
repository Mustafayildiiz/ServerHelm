-- name: CreateServiceEvent :exec
INSERT INTO service_events (service_id, from_status, to_status, occurred_at)
VALUES (@service_id, @from_status, @to_status, @occurred_at);
