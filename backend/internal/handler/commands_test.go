package handler_test

import (
	"time"

	"github.com/google/uuid"
)

// storedCommand adds a command without the API and returns its id.
func (e *env) storedCommand(by session, serverID, serviceID, action, status string) string {
	e.t.Helper()
	id := uuid.NewString()
	e.exec(`INSERT INTO commands (id, server_id, service_id, requested_by, action, status, idempotency_key, created_at, expires_at)
		VALUES ($1, $2, $3, $4, $5, $6, gen_random_uuid(), $7, $8)`,
		id, serverID, serviceID, by.userID, action, status, e.clk.Now(), e.clk.Now().Add(5*time.Minute))
	return id
}

func (e *env) ack(key, commandID string) response {
	e.t.Helper()
	return e.do("POST", "/agent/v1/commands/"+commandID+"/ack", key, nil)
}

func (e *env) finish(key, commandID string, result obj) response {
	e.t.Helper()
	return e.do("POST", "/agent/v1/commands/"+commandID+"/result", key, result)
}

// command asks a service to do something, with a new idempotency key.
func (e *env) command(by session, serviceID, action string) response {
	e.t.Helper()
	return e.do("POST", commandPath(serviceID, action), by.access, commandBody(action, uuid.NewString()))
}

// commandPath returns the route for an action. Reading logs has its own.
func commandPath(serviceID, action string) string {
	if action == "logs_tail" {
		return "/api/v1/services/" + serviceID + "/logs"
	}
	return "/api/v1/services/" + serviceID + "/commands"
}

func commandBody(action, key string) obj {
	if action == "logs_tail" {
		return obj{"idempotency_key": key}
	}
	return obj{"action": action, "idempotency_key": key}
}
