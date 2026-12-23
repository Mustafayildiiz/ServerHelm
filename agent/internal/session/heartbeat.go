package session

import (
	"context"
	"log/slog"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

// heartbeatInterval is fixed by docs/03-mimari.md; the backend reports the
// server as offline after 90 seconds without a heartbeat.
const heartbeatInterval = 30 * time.Second

// Heartbeat returns a task that reports the agent as online every 30 seconds.
// info is called for every request. The answers keep server up to date.
func Heartbeat(clk clock.Clock, server *clock.Server, logger *slog.Logger, info func() api.HeartbeatRequest) Task {
	return func(ctx context.Context, client *api.AgentClient) error {
		var backoff api.Backoff
		connected, failing := false, false
		for {
			wait := heartbeatInterval
			sentAt := clk.Now()
			resp, err := client.Heartbeat(ctx, info())
			switch {
			case err == nil:
				server.Sync(sentAt, resp.ServerTime)
				backoff.Reset()
				if !connected {
					logger.Info("connected to backend")
				}
				connected, failing = true, false
			case ctx.Err() != nil:
				return ctx.Err()
			case api.IsRevoked(err):
				return err
			default:
				wait = backoff.Next()
				if !failing {
					logger.Warn("backend is not reachable, retrying", "error", err)
				}
				connected, failing = false, true
			}
			if err := clock.Sleep(ctx, clk, wait); err != nil {
				return err
			}
		}
	}
}
