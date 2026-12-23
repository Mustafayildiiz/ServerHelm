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
