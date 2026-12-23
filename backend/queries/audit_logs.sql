-- name: CreateAuditLog :exec
INSERT INTO audit_logs (actor_user_id, server_id, action, result, target_type, target_id, ip, metadata, created_at)
VALUES (@actor_user_id, @server_id, @action, @result, @target_type, @target_id, @ip, @metadata, @created_at);
