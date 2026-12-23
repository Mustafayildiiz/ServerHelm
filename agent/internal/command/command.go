// Package command executes the commands that the backend has queued for this
// machine. The rules are in docs/moduller/komut-kuyrugu.md: only four actions,
// only on labeled containers, and each command at most once.
package command

import (
	"context"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
)

const (
	// resultWindow is fixed by docs/moduller/komut-kuyrugu.md. The backend does
	// not wait longer either.
	resultWindow = 120 * time.Second
	// ackMargin is left between the last acknowledgement and the expiry, so that
	// the command can still be executed.
	ackMargin = time.Second
	// lastResultTimeout bounds the only attempt after the agent was stopped.
	lastResultTimeout = 5 * time.Second
	// minPollPeriod keeps a backend that answers at once from being asked all
	// the time. Normally it holds a request for 25 seconds.
	minPollPeriod = time.Second
	// maxMessageLength is fixed by docs/18-metinler.md, in characters.
	maxMessageLength = 200
)

var actions = []api.CommandAction{api.ActionStart, api.ActionStop, api.ActionRestart, api.ActionLogsTail}

var (
	errExpired   = errors.New("command has expired")
	errForbidden = errors.New("action is not allowed")
)

// Run returns a task that fetches commands and executes them one after another.
// server has to be kept up to date by session.Heartbeat; before the first
// heartbeat no command is fetched. The task remembers the executed commands
// even when it is started again for another session.
func Run(engine docker.Engine, clk clock.Clock, server *clock.Server, logger *slog.Logger) session.Task {
	r := &runner{engine: engine, clock: clk, server: server, logger: logger}
	return r.run
}

type runner struct {
	engine docker.Engine
	clock  clock.Clock
	server *clock.Server
	logger *slog.Logger
	seen   memory
}

func (r *runner) run(ctx context.Context, backend *api.AgentClient) error {
	// With a wrong local clock valid commands would look expired.
	if err := r.server.Wait(ctx); err != nil {
		return err
	}
	var backoff api.Backoff
	failing := false
	for {
		asked := r.clock.Now()
		commands, err := backend.PollCommands(ctx)
		var wait time.Duration
		switch {
		case err == nil:
			backoff.Reset()
			failing = false
			found, err := r.handleAll(ctx, backend, commands)
			if err != nil {
				return err
			}
			if !found {
				wait = minPollPeriod - r.clock.Now().Sub(asked)
			}
		case ctx.Err() != nil:
			return ctx.Err()
		case api.IsRevoked(err):
			return err
		default:
			wait = backoff.Next()
			if !failing {
				r.logger.Warn("commands cannot be fetched, retrying", "error", err)
			}
			failing = true
		}
		if err := clock.Sleep(ctx, r.clock, wait); err != nil {
			return err
		}
	}
}

// handleAll returns whether there was a new command. Like handle it returns an
// error only if the session has ended.
func (r *runner) handleAll(ctx context.Context, backend *api.AgentClient, commands []api.AgentCommand) (found bool, err error) {
	for _, c := range commands {
		if ctx.Err() != nil {
			// The backend lets the remaining commands expire.
			return found, ctx.Err()
		}
		// Remembered before anything else happens: "at most once" also holds for
		// a command that fails half way.
		if !r.seen.add(c.ID) {
			r.logger.Warn("command was delivered again and is ignored", "command", c.ID)
			continue
		}
		found = true
		if err := r.handle(ctx, backend, c); err != nil {
			return found, err
		}
	}
	return found, nil
}

func (r *runner) handle(ctx context.Context, backend *api.AgentClient, c api.AgentCommand) error {
	if _, err := r.check(ctx, c); err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return r.report(ctx, backend, c, unsuccessful(api.OutcomeRejected, err))
	}
	if acknowledged, err := r.acknowledge(ctx, backend, c); err != nil || !acknowledged {
		return err
	}

	// The acknowledgement can take minutes. From here on the result is "failed"
	// instead of "rejected", because the backend already counts the command as
	// being executed.
	container, err := r.check(ctx, c)
	if ctx.Err() != nil {
		return ctx.Err() // not executed; the backend ends the command
	}
	if err != nil {
		return r.report(ctx, backend, c, unsuccessful(api.OutcomeFailed, err))
	}
	r.logger.Info("executing command", "command", c.ID, "action", c.Action, "service", c.ExternalRef)
	// Stopping the agent or revoking its token must not cut the operation in
	// half: an interrupted restart could leave the container stopped. Package
	// docker limits how long it takes.
	result, err := execute(context.WithoutCancel(ctx), container, c)
	if err != nil {
		result = unsuccessful(api.OutcomeFailed, err)
	}
	return r.report(ctx, backend, c, result)
}

// check decides whether the command may be executed right now.
func (r *runner) check(ctx context.Context, c api.AgentCommand) (*docker.Container, error) {
	if !r.server.Now().Before(c.ExpiresAt) {
		return nil, errExpired
	}
	if !slices.Contains(actions, c.Action) {
		return nil, errForbidden
	}
	return docker.Find(ctx, r.engine, c.ExternalRef)
}

func execute(ctx context.Context, container *docker.Container, c api.AgentCommand) (api.CommandResult, error) {
	result := api.CommandResult{Outcome: api.OutcomeSucceeded}
	var err error
	switch c.Action {
	case api.ActionStart:
		err = container.Start(ctx)
	case api.ActionStop:
		err = container.Stop(ctx)
	case api.ActionRestart:
		err = container.Restart(ctx)
	case api.ActionLogsTail:
		var output string
		output, err = container.Logs(ctx, c.Args.Lines)
		result.Output = &output
	default:
		err = errForbidden
	}
	return result, err
}

// acknowledge asks the backend whether the command may be executed. Everything
// but a clear yes means no. The error is not nil if the session has ended.
func (r *runner) acknowledge(ctx context.Context, backend *api.AgentClient, c api.AgentCommand) (bool, error) {
	var backoff api.Backoff
	for {
		err := backend.AckCommand(ctx, c.ID)
		switch {
		case err == nil:
			return true, nil
		case ctx.Err() != nil:
			return false, ctx.Err()
		case api.IsRevoked(err):
			return false, err
		}
		left := c.ExpiresAt.Sub(r.server.Now()) - ackMargin
		// The backend may have received the request, so "rejected" would be
		// wrong. It ends the command itself.
		if !api.IsTemporary(err) || left <= 0 {
			r.logger.Warn("command is dropped, it was not acknowledged", "command", c.ID, "error", err)
			return false, nil
		}
		if err := clock.Sleep(ctx, r.clock, min(backoff.Next(), left)); err != nil {
			return false, err
		}
	}
}

// report delivers the result of a command. The error is not nil if the session
// has ended.
func (r *runner) report(ctx context.Context, backend *api.AgentClient, c api.AgentCommand, result api.CommandResult) error {
	r.logger.Info("command finished", "command", c.ID, "outcome", result.Outcome)
	giveUp := r.clock.Now().Add(resultWindow)
	var backoff api.Backoff
	for {
		err := backend.SendResult(ctx, c.ID, result)
		switch {
		case err == nil:
			return nil
		case ctx.Err() != nil:
			return r.reportLast(ctx, backend, c, result)
		case api.IsRevoked(err):
			return err
		case api.HasCode(err, api.CodeCommandFinished):
			// An earlier attempt arrived or the backend did not wait any longer.
			return nil
		}
		left := giveUp.Sub(r.clock.Now())
		if !api.IsTemporary(err) || left <= 0 {
			r.logger.Warn("command result was not delivered", "command", c.ID, "error", err)
			return nil
		}
		if clock.Sleep(ctx, r.clock, min(backoff.Next(), left)) != nil {
			return r.reportLast(ctx, backend, c, result)
		}
	}
}

// reportLast tries once more after the session has ended, unless the token is
// not to be used any more. Without it, stopping the agent during a command
// would show the command as timed out although it was executed.
func (r *runner) reportLast(ctx context.Context, backend *api.AgentClient, c api.AgentCommand, result api.CommandResult) error {
	if !errors.Is(context.Cause(ctx), session.ErrTokenGone) {
		last, cancel := context.WithTimeout(context.WithoutCancel(ctx), lastResultTimeout)
		defer cancel()
		err := backend.SendResult(last, c.ID, result)
		if err == nil || api.HasCode(err, api.CodeCommandFinished) {
			return ctx.Err()
		}
	}
	r.logger.Warn("command result was not delivered, the session has ended", "command", c.ID)
	return ctx.Err()
}

func unsuccessful(outcome api.CommandOutcome, err error) api.CommandResult {
	text := message(err)
	return api.CommandResult{Outcome: outcome, Message: &text}
}

// message returns the text of docs/18-metinler.md for an error.
func message(err error) string {
	var daemonErr *docker.DaemonError
	switch {
	case errors.Is(err, errExpired):
		return "Komutun süresi geçmiş"
	case errors.Is(err, errForbidden):
		return "İzin verilmeyen eylem"
	case errors.Is(err, docker.ErrNotFound):
		return "Konteyner bulunamadı"
	case errors.Is(err, docker.ErrNotLabeled):
		return "Konteyner artık ServerHelm etiketi taşımıyor"
	case errors.As(err, &daemonErr):
		return shorten(daemonErr.Message)
	default:
		return "Docker'a ulaşılamıyor"
	}
}

// shorten also removes NUL, which PostgreSQL cannot store.
func shorten(text string) string {
	runes := []rune(strings.ReplaceAll(strings.ToValidUTF8(text, ""), "\x00", ""))
	return string(runes[:min(len(runes), maxMessageLength)])
}
