package api_test

import (
	"bytes"
	"encoding/json"
	"fmt"
	"log/slog"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

func TestSecretIsNeverPrinted(t *testing.T) {
	const value = "shagt_hidden"
	secret := api.Secret(value)
	response := api.PairStatusResponse{Status: api.PairApproved, AgentToken: secret}

	for _, verb := range []string{"%v", "%+v", "%#v", "%s", "%q", "%x", "%d"} {
		assertNoSecret(t, fmt.Sprintf(verb, secret), value, fmt.Sprintf("%x", value))
		assertNoSecret(t, fmt.Sprintf(verb, response), value, fmt.Sprintf("%x", value))
	}

	var logs bytes.Buffer
	for _, handler := range []slog.Handler{slog.NewJSONHandler(&logs, nil), slog.NewTextHandler(&logs, nil)} {
		slog.New(handler).Info("test", "token", secret, "response", response, "error", fmt.Errorf("bad token %s", secret))
	}
	assertNoSecret(t, logs.String(), value)

	encoded, err := json.Marshal(response)
	if err != nil {
		t.Fatal(err)
	}
	assertNoSecret(t, string(encoded), value)
}

func TestIsAgentToken(t *testing.T) {
	for _, token := range []api.Secret{"shagt_abc-DEF_123", "shagt_ab+c/d.e=="} {
		if !token.IsAgentToken() {
			t.Errorf("%q was rejected", string(token))
		}
	}
	for _, token := range []api.Secret{"", "shagt_", "shagt_abc\r\nX: y", "shagt_abc\n", "shagt_a b", "shagt_ç", "test-pairing-secret"} {
		if token.IsAgentToken() {
			t.Errorf("%q was accepted", string(token))
		}
	}
}
