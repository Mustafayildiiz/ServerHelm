package handler

import (
	"encoding/json"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

func TestUserResponseIsUTC(t *testing.T) {
	local := time.Date(2026, 1, 31, 15, 0, 0, 0, time.FixedZone("TRT", 3*60*60))
	raw, err := json.Marshal(newUserResponse(repository.User{CreatedAt: local}))
	if err != nil || !strings.Contains(string(raw), `"created_at":"2026-01-31T12:00:00Z"`) {
		t.Errorf("json = %s, err = %v", raw, err)
	}
}
