package api

import (
	"fmt"
	"log/slog"
	"regexp"
)

const redacted = "[redacted]"

// Secret is a credential such as the agent token. It never prints its value:
// fmt, slog and encoding/json all see "[redacted]". Convert it with
// string(secret) only where the value itself is needed.
type Secret string

// Format implements fmt.Formatter for every verb.
func (Secret) Format(s fmt.State, _ rune) {
	_, _ = s.Write([]byte(redacted))
}

// String implements fmt.Stringer.
func (Secret) String() string {
	return redacted
}

// LogValue implements slog.LogValuer.
func (Secret) LogValue() slog.Value {
	return slog.StringValue(redacted)
}

// MarshalText implements encoding.TextMarshaler. Decoding is not affected.
func (Secret) MarshalText() ([]byte, error) {
	return []byte(redacted), nil
}

// The contract fixes only the prefix, so any encoding that is safe in an HTTP
// header is accepted: refusing a token would waste its single delivery.
var agentTokenPattern = regexp.MustCompile(`^shagt_[!-~]{1,256}$`)

// IsAgentToken reports whether s has the shape of an agent token. The backend
// answers a token of any other shape with "unauthorized" instead of
// "agent_revoked", so such a value is never sent.
func (s Secret) IsAgentToken() bool {
	return agentTokenPattern.MatchString(string(s))
}
