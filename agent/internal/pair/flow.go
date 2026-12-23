// Package pair connects the agent to a server record. The agent shows a code,
// the owner enters it in the mobile app, and the agent receives its token.
package pair

import (
	"context"
	"errors"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

const (
	// codeLifetime is fixed by docs/03-mimari.md. The backend decides when a
	// code expires; the agent measures the time itself only to be able to stop
	// when the backend cannot be asked.
	codeLifetime  = 10 * time.Minute
	expiryGrace   = time.Minute
	minPollPeriod = time.Second
)

var (
	// ErrExpired means that nobody entered the code in time.
	ErrExpired = errors.New("pairing code expired")
	// ErrTokenLost means that the pairing was approved, but the only response
	// that holds the token did not arrive.
	ErrTokenLost = errors.New("agent token was not received")
)

// Result is a completed pairing.
type Result struct {
	Token      api.Secret
	ServerName string
}

// Flow performs a pairing without any user interface.
type Flow struct {
	Client *api.Client
	Clock  clock.Clock
}

// Run requests a code, passes it to onCode and waits until it is approved. It
// returns ErrExpired, ErrTokenLost, ctx.Err() or an error of the api package.
func (f Flow) Run(ctx context.Context, info api.PairStartRequest, onCode func(code string)) (Result, error) {
	started, err := f.Client.PairStart(ctx, info)
	if err != nil {
		return Result{}, err
	}
	deadline := f.Clock.Now().Add(codeLifetime)
	onCode(started.Code)

	var backoff api.Backoff
	for {
		asked := f.Clock.Now()
		status, err := f.Client.PairStatus(ctx, started.PairingSecret)
		now := f.Clock.Now()

		var wait time.Duration
		switch {
		case ctx.Err() != nil && err != nil:
			return Result{}, ctx.Err()
		case api.IsTemporary(err):
			if now.After(deadline) {
				return Result{}, err
			}
			wait = backoff.Next()
		case api.HasCode(err, api.CodeUnauthorized):
			// The backend forgets the pairing secret once the token is sent.
			return Result{}, ErrTokenLost
		case err != nil:
			return Result{}, err
		case status.Status == api.PairApproved:
			if !status.AgentToken.IsAgentToken() {
				return Result{}, ErrTokenLost
			}
			return Result{Token: status.AgentToken, ServerName: status.ServerName}, nil
		case status.Status == api.PairExpired, now.After(deadline.Add(expiryGrace)):
			return Result{}, ErrExpired
		default:
			// Normally the backend has just held the request for 25 seconds.
			backoff.Reset()
			wait = minPollPeriod - now.Sub(asked)
		}
		if err := clock.Sleep(ctx, f.Clock, wait); err != nil {
			return Result{}, err
		}
	}
}
