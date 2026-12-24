package service

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/longpoll"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

const (
	// maxDelivered is how many commands one poll hands out.
	maxDelivered = 10
	// maxOutputBytes is how much of a log is kept, counted from its end.
	maxOutputBytes = 64 << 10

	auditCommandCreated  = "command.created"
	auditCommandFinished = "command.finished"
	auditCommandDenied   = "command.denied"
	auditTargetService   = "service"
)

// Action is what a command does.
type Action string

// Actions from docs/moduller/komut-kuyrugu.md. There are no others.
const (
	ActionStart    Action = "start"
	ActionStop     Action = "stop"
	ActionRestart  Action = "restart"
	ActionLogsTail Action = "logs_tail"
)

func (a Action) permission() authz.Permission {
	switch a {
	case ActionStart:
		return authz.ServiceStart
	case ActionStop:
		return authz.ServiceStop
	case ActionRestart:
		return authz.ServiceRestart
	case ActionLogsTail:
		return authz.LogsRead
	default:
		return "" // nobody has it
	}
}

// CommandStatus is the state of a command.
type CommandStatus string

// The state machine of docs/03-mimari.md:
//
//	queued -> sent -> acked -> succeeded, failed
//	          sent -> rejected
//	queued, sent, acked -> timeout
const (
	CommandQueued    CommandStatus = "queued"
	CommandSent      CommandStatus = "sent"
	CommandAcked     CommandStatus = "acked"
	CommandSucceeded CommandStatus = "succeeded"
	CommandFailed    CommandStatus = "failed"
	CommandRejected  CommandStatus = "rejected"
	CommandTimeout   CommandStatus = "timeout"
)

// Valid reports whether s is a known value.
func (s CommandStatus) Valid() bool {
	switch s {
	case CommandQueued, CommandSent, CommandAcked, CommandSucceeded, CommandFailed, CommandRejected, CommandTimeout:
		return true
	default:
		return false
	}
}

// CommandsConfig lists the dependencies of Commands.
type CommandsConfig struct {
	Store *repository.Store
	Clock clock.Clock
	Polls *longpoll.Hub
	// TTL is how long a command waits for its acknowledgment.
	TTL time.Duration
	// ExecTimeout is how long an acknowledged command waits for its result.
	ExecTimeout time.Duration
}

// Commands implements the command queue between users and agents.
type Commands struct {
	store       *repository.Store
	clk         clock.Clock
	auth        *authz.Authorizer
	audit       *Audit
	polls       *longpoll.Hub
	ttl         time.Duration
	execTimeout time.Duration

	mu       sync.Mutex
	polled   int               // number of polls so far
	lastPoll map[uuid.UUID]int // the newest open poll of each agent
}

// NewCommands validates cfg and returns a Commands service.
func NewCommands(cfg CommandsConfig) (*Commands, error) {
	if cfg.TTL <= 0 {
		return nil, errors.New("COMMAND_TTL must be positive")
	}
	if cfg.ExecTimeout <= 0 {
		return nil, errors.New("COMMAND_EXEC_TIMEOUT must be positive")
	}
	return &Commands{
		store:       cfg.Store,
		clk:         cfg.Clock,
		auth:        authz.New(cfg.Store),
		audit:       NewAudit(cfg.Store, cfg.Clock),
		polls:       cfg.Polls,
		ttl:         cfg.TTL,
		execTimeout: cfg.ExecTimeout,
		lastPoll:    map[uuid.UUID]int{},
	}, nil
}

// CommandRequest is what a user asks a service to do.
type CommandRequest struct {
	ServiceID uuid.UUID
	Action    Action
	Lines     int // of ActionLogsTail, zero for the others
	// IdempotencyKey is the same when a client repeats a request.
	IdempotencyKey uuid.UUID
}

// commandArgs is commands.args.
type commandArgs struct {
	Lines int `json:"lines,omitempty"`
}

// Create queues a command and wakes the agent. When the user already gave a command
// with the same key, that one is returned and created is false. A member without the
// permission is recorded as command.denied.
func (c *Commands) Create(ctx context.Context, actor Actor, req CommandRequest) (command repository.ListCommandsRow, created bool, err error) {
	service, err := getService(ctx, c.store.Queries, req.ServiceID)
	if err != nil {
		return repository.ListCommandsRow{}, false, err
	}
	command, created, err = c.create(ctx, actor, service.ServerID, req)
	if errors.Is(err, apperr.ErrForbidden) {
		if auditErr := c.audit.RecordDenied(ctx, AuditEntry{
			Actor: &actor, ServerID: &service.ServerID, Action: auditCommandDenied,
			TargetType: auditTargetService, TargetID: &service.ID,
			Metadata: map[string]any{"service_name": service.Name, "action": req.Action},
		}); auditErr != nil {
			err = auditErr
		}
	}
	if err != nil {
		return repository.ListCommandsRow{}, false, err
	}
	if created {
		c.polls.Wake(service.ServerID)
	}
	return command, created, nil
}

func (c *Commands) create(ctx context.Context, actor Actor, serverID uuid.UUID, req CommandRequest) (command repository.ListCommandsRow, created bool, err error) {
	if err := c.auth.Can(ctx, actor.UserID, serverID, req.Action.permission(), &req.ServiceID); err != nil {
		return repository.ListCommandsRow{}, false, err
	}
	args, err := json.Marshal(commandArgs{Lines: req.Lines})
	if err != nil {
		return repository.ListCommandsRow{}, false, fmt.Errorf("encode arguments: %w", err)
	}
	err = c.store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := lockServer(ctx, q, serverID); err != nil {
			return err
		}
		// The actor may have lost the permission while waiting for the lock.
		if err := authz.New(q).Can(ctx, actor.UserID, serverID, req.Action.permission(), &req.ServiceID); err != nil {
			return err
		}
		// Before every other rule: a repeated request must not fail because of the
		// command it created itself.
		earlier, err := q.FindRepeatedCommand(ctx, repository.FindRepeatedCommandParams{
			RequestedBy: actor.UserID, IdempotencyKey: req.IdempotencyKey,
			ServiceID: req.ServiceID, Action: string(req.Action), Args: args,
		})
		id := earlier.ID
		switch {
		case errors.Is(err, pgx.ErrNoRows):
			if id, err = c.queue(ctx, q, actor, serverID, req, args); err != nil {
				return err
			}
			created = true
		case err != nil:
			return fmt.Errorf("look for a repeated command: %w", err)
		case !earlier.SameRequest:
			return apperr.New(apperr.CodeIdempotencyConflict)
		}
		command, err = getCommand(ctx, q, actor.UserID, serverID, id)
		return err
	})
	return command, created, err
}

// queue adds a command to the queue. It needs the lock on the server, which keeps the
// state of the service and its other commands still.
func (c *Commands) queue(ctx context.Context, q *repository.Queries, actor Actor, serverID uuid.UUID, req CommandRequest, args []byte) (uuid.UUID, error) {
	service, err := getService(ctx, q, req.ServiceID)
	if err != nil {
		return uuid.Nil, err
	}
	if RunState(service.Status) == StateMissing {
		return uuid.Nil, apperr.New(apperr.CodeServiceMissing)
	}
	if req.Action != ActionLogsTail {
		active, err := q.HasActiveCommand(ctx, service.ID)
		if err != nil {
			return uuid.Nil, fmt.Errorf("look for an active command: %w", err)
		}
		if active {
			return uuid.Nil, apperr.New(apperr.CodeCommandInProgress)
		}
	}
	now := c.clk.Now()
	id, err := q.CreateCommand(ctx, repository.CreateCommandParams{
		ServerID: serverID, ServiceID: service.ID, RequestedBy: actor.UserID, Action: string(req.Action), Args: args,
		IdempotencyKey: req.IdempotencyKey, CreatedAt: now, ExpiresAt: now.Add(c.ttl),
	})
	if errors.Is(err, pgx.ErrNoRows) {
		// The lock covers only this server. The key was used on another one just now.
		return uuid.Nil, apperr.New(apperr.CodeIdempotencyConflict)
	}
	if err != nil {
		return uuid.Nil, fmt.Errorf("create command: %w", err)
	}
	return id, c.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &serverID, Action: auditCommandCreated,
		TargetType: auditTargetService, TargetID: &service.ID,
		Metadata: map[string]any{"service_name": service.Name, "action": req.Action, "command_id": id},
	})
}

// Get returns one command to the member who gave it and to members who may read the
// whole history. For everyone else it does not exist.
func (c *Commands) Get(ctx context.Context, userID, commandID uuid.UUID) (repository.ListCommandsRow, error) {
	origin, err := c.store.GetCommandOrigin(ctx, commandID)
	if errors.Is(err, pgx.ErrNoRows) {
		return repository.ListCommandsRow{}, apperr.ErrNotFound
	}
	if err != nil {
		return repository.ListCommandsRow{}, fmt.Errorf("load command: %w", err)
	}
	readsAll, err := c.readsHistory(ctx, userID, origin.ServerID)
	if err != nil {
		return repository.ListCommandsRow{}, err
	}
	if !readsAll && origin.RequestedBy != userID {
		return repository.ListCommandsRow{}, apperr.ErrNotFound
	}
	return getCommand(ctx, c.store.Queries, userID, origin.ServerID, commandID)
}

// CommandFilter narrows a list of commands. Zero values do not filter.
type CommandFilter struct {
	ServiceID *uuid.UUID
	Statuses  []CommandStatus
	From      *time.Time // inclusive
	To        *time.Time // exclusive
}

// List returns the commands of the server, newest first. Members who may not read the
// whole history get their own commands.
func (c *Commands) List(ctx context.Context, userID, serverID uuid.UUID, filter CommandFilter, page httpx.PageParams) (httpx.Page[repository.ListCommandsRow], error) {
	none := httpx.Page[repository.ListCommandsRow]{}
	if err := c.auth.Can(ctx, userID, serverID, authz.ServerView, nil); err != nil {
		return none, err
	}
	readsAll, err := c.readsHistory(ctx, userID, serverID)
	if err != nil {
		return none, err
	}
	params := repository.ListCommandsParams{
		ServerID: serverID, ServiceID: filter.ServiceID, CreatedFrom: filter.From, CreatedBefore: filter.To,
		MaxRows: int32(page.Limit) + 1,
	}
	if !readsAll {
		params.RequestedBy = &userID
	}
	for _, status := range filter.Statuses {
		params.Statuses = append(params.Statuses, string(status))
	}
	if page.Cursor != nil {
		params.CursorTime, params.CursorID = &page.Cursor.Time, &page.Cursor.ID
	}
	commands, err := loadCommands(ctx, c.store.Queries, userID, params)
	if err != nil {
		return none, err
	}
	return firstPage(commands, page.Limit, func(c repository.ListCommandsRow) (time.Time, uuid.UUID) { return c.CreatedAt, c.ID }), nil
}

// firstPage cuts rows to a page. A query must ask for one row more than limit, which
// tells whether there is a next page. position returns what the rows are sorted by.
func firstPage[T any](rows []T, limit int, position func(T) (time.Time, uuid.UUID)) httpx.Page[T] {
	if len(rows) <= limit {
		return httpx.NewPage(rows, nil)
	}
	rows = rows[:limit]
	next := httpx.EncodeCursor(position(rows[limit-1]))
	return httpx.NewPage(rows, &next)
}

func (c *Commands) readsHistory(ctx context.Context, userID, serverID uuid.UUID) (bool, error) {
	err := c.auth.Can(ctx, userID, serverID, authz.CommandHistory, nil)
	if errors.Is(err, apperr.ErrForbidden) {
		return false, nil
	}
	return err == nil, err
}

func getCommand(ctx context.Context, q *repository.Queries, userID, serverID, commandID uuid.UUID) (repository.ListCommandsRow, error) {
	commands, err := loadCommands(ctx, q, userID, repository.ListCommandsParams{ServerID: serverID, ID: &commandID, MaxRows: 1})
	if err != nil {
		return repository.ListCommandsRow{}, err
	}
	if len(commands) == 0 {
		return repository.ListCommandsRow{}, apperr.ErrNotFound
	}
	return commands[0], nil
}

// loadCommands returns commands as userID may see them: with log output only where
// they may read the logs of the service at this moment.
func loadCommands(ctx context.Context, q *repository.Queries, userID uuid.UUID, arg repository.ListCommandsParams) ([]repository.ListCommandsRow, error) {
	commands, err := q.ListCommands(ctx, arg)
	if err != nil {
		return nil, fmt.Errorf("load commands: %w", err)
	}
	var withOutput []uuid.UUID
	for _, command := range commands {
		if command.Output.Valid {
			withOutput = append(withOutput, command.ServiceID)
		}
	}
	if len(withOutput) == 0 {
		return commands, nil
	}
	capabilities, err := authz.New(q).ServiceCapabilities(ctx, userID, arg.ServerID, withOutput)
	if err != nil {
		return nil, err
	}
	for i := range commands {
		if !slices.Contains(capabilities[commands[i].ServiceID], authz.LogsRead) {
			commands[i].Output = pgtype.Text{}
		}
	}
	return commands, nil
}

// Poll hands out the commands waiting for the agent's server, oldest first. When
// there are none it waits for one, at most longpoll.MaxWait.
//
// A new poll ends an older one of the same agent. The older connection is probably
// dead, and commands handed out there would be lost.
func (c *Commands) Poll(ctx context.Context, agent AgentPrincipal) ([]repository.DeliverCommandsRow, error) {
	number := c.openPoll(agent)
	defer c.closePoll(agent, number)
	c.polls.Wake(agent.ServerID)

	var delivered []repository.DeliverCommandsRow
	err := c.polls.Poll(ctx, agent.ServerID, longpoll.MaxWait, func(ctx context.Context) (bool, error) {
		replaced := false
		err := c.store.InTx(ctx, func(q *repository.Queries) error {
			// Also ends the wait of an agent that was revoked meanwhile. It must not
			// take the commands meant for the next one.
			if _, err := lockAgentServer(ctx, q, agent); err != nil {
				return err
			}
			if replaced = !c.isNewestPoll(agent, number); replaced {
				return nil
			}
			var err error
			delivered, err = q.DeliverCommands(ctx, repository.DeliverCommandsParams{
				ServerID: agent.ServerID, Now: c.clk.Now(), MaxRows: maxDelivered,
			})
			if err != nil {
				return fmt.Errorf("deliver commands: %w", err)
			}
			return nil
		})
		return replaced || len(delivered) > 0, err
	})
	if err != nil {
		return nil, err
	}
	return delivered, nil
}

func (c *Commands) openPoll(agent AgentPrincipal) int {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.polled++
	c.lastPoll[agent.ID] = c.polled
	return c.polled
}

func (c *Commands) isNewestPoll(agent AgentPrincipal, number int) bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.lastPoll[agent.ID] == number
}

func (c *Commands) closePoll(agent AgentPrincipal, number int) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.lastPoll[agent.ID] == number {
		delete(c.lastPoll, agent.ID)
	}
}

// Ack confirms that the agent is about to run the command. Only a nil error allows it
// to. An agent that did not get the answer may ask again.
func (c *Commands) Ack(ctx context.Context, agent AgentPrincipal, commandID uuid.UUID) error {
	return c.store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := lockAgentServer(ctx, q, agent); err != nil {
			return err
		}
		command, err := q.AckCommand(ctx, repository.AckCommandParams{ID: commandID, ServerID: agent.ServerID, Now: c.clk.Now()})
		if errors.Is(err, pgx.ErrNoRows) {
			// An acknowledged command is always this agent's own: revoking an agent
			// ends all commands of its server.
			if status, err := commandStatus(ctx, q, agent, commandID); err != nil || status == CommandAcked {
				return err
			}
			return apperr.New(apperr.CodeCommandFinished)
		}
		if err != nil {
			return fmt.Errorf("acknowledge command: %w", err)
		}
		if Action(command.Action) != ActionStop {
			return nil
		}
		return setStopExpected(ctx, q, command.ServiceID, true)
	})
}

// CommandResult is what the agent reports about a command.
type CommandResult struct {
	Outcome CommandStatus // CommandSucceeded, CommandFailed or CommandRejected
	Message string
	Output  *string // log lines, nil when there are none to report
}

// Finish stores the result of a command. Only an acknowledged command can succeed or
// fail, and only one that was not acknowledged can be rejected.
func (c *Commands) Finish(ctx context.Context, agent AgentPrincipal, commandID uuid.UUID, result CommandResult) error {
	from := CommandAcked
	if result.Outcome == CommandRejected {
		from = CommandSent
	}
	return c.store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := lockAgentServer(ctx, q, agent); err != nil {
			return err
		}
		now := c.clk.Now()
		command, err := q.FinishCommand(ctx, repository.FinishCommandParams{
			ID: commandID, ServerID: agent.ServerID, FromStatus: string(from), Status: string(result.Outcome), Now: now,
		})
		if errors.Is(err, pgx.ErrNoRows) {
			if _, err := commandStatus(ctx, q, agent, commandID); err != nil {
				return err
			}
			return apperr.New(apperr.CodeCommandFinished)
		}
		if err != nil {
			return fmt.Errorf("finish command: %w", err)
		}
		if endsExpectedStop(Action(command.Action), result.Outcome) {
			if err := setStopExpected(ctx, q, command.ServiceID, false); err != nil {
				return err
			}
		}
		params := repository.CreateCommandResultParams{
			CommandID: command.ID, Success: result.Outcome == CommandSucceeded,
			Message: cleanText(result.Message, maxAgentText), FinishedAt: now,
		}
		// An empty log is a result too, so it is not stored as NULL.
		if Action(command.Action) == ActionLogsTail && result.Output != nil {
			params.Output = pgtype.Text{String: cleanOutput(*result.Output), Valid: true}
		}
		if err := q.CreateCommandResult(ctx, params); err != nil {
			return fmt.Errorf("store command result: %w", err)
		}
		return recordFinished(ctx, q, c.audit, agent.ServerID, repository.TimeoutCommandsRow(command), result.Outcome)
	})
}

// commandStatus says why a conditional update matched nothing. A command of another
// server is apperr.ErrNotFound.
func commandStatus(ctx context.Context, q *repository.Queries, agent AgentPrincipal, commandID uuid.UUID) (CommandStatus, error) {
	status, err := q.GetCommandStatus(ctx, repository.GetCommandStatusParams{ID: commandID, ServerID: agent.ServerID})
	if errors.Is(err, pgx.ErrNoRows) {
		return "", apperr.ErrNotFound
	}
	if err != nil {
		return "", fmt.Errorf("load command status: %w", err)
	}
	return CommandStatus(status), nil
}

// endsExpectedStop reports whether the service is not stopped on purpose any more after a
// command with this result. A start that failed leaves a stopped service as it was.
func endsExpectedStop(action Action, outcome CommandStatus) bool {
	switch action {
	case ActionStart, ActionRestart:
		return outcome == CommandSucceeded
	case ActionStop:
		return outcome == CommandFailed
	default:
		return false
	}
}

func setStopExpected(ctx context.Context, q *repository.Queries, serviceID uuid.UUID, expected bool) error {
	if err := q.SetStopExpected(ctx, repository.SetStopExpectedParams{ID: serviceID, StopExpected: expected}); err != nil {
		return fmt.Errorf("set expected stop: %w", err)
	}
	return nil
}

// cleanOutput makes log lines storable and keeps the end of a log that is too long.
func cleanOutput(output string) string {
	output = strings.ReplaceAll(output, "\x00", "")
	if len(output) <= maxOutputBytes {
		return output
	}
	output = output[len(output)-maxOutputBytes:]
	for !utf8.RuneStart(output[0]) {
		output = output[1:]
	}
	return output
}

// TimeoutOverdue ends the commands that no agent acknowledged in time and those whose
// result did not arrive in time.
func (c *Commands) TimeoutOverdue(ctx context.Context) error {
	now := c.clk.Now()
	servers, err := c.store.ListServersWithOverdueCommands(ctx, repository.ListServersWithOverdueCommandsParams{
		Now: now, AckedBefore: now.Add(-c.execTimeout),
	})
	if err != nil {
		return fmt.Errorf("look for overdue commands: %w", err)
	}
	// One transaction per server. Locking commands of several servers first and the
	// servers later, for the audit records, could deadlock with an agent's request.
	var failed []error
	for _, serverID := range servers {
		err := c.store.InTx(ctx, func(q *repository.Queries) error {
			if _, err := lockServer(ctx, q, serverID); err != nil {
				return err
			}
			return timeoutCommands(ctx, q, c.audit, repository.TimeoutCommandsParams{
				ServerID: serverID, Now: now, AckedBefore: now.Add(-c.execTimeout),
			})
		})
		if err != nil && !errors.Is(err, apperr.ErrNotFound) { // deleted meanwhile
			failed = append(failed, err)
		}
	}
	return errors.Join(failed...)
}

// timeoutCommands ends the commands that arg selects. It needs the lock on the server.
func timeoutCommands(ctx context.Context, q *repository.Queries, audit *Audit, arg repository.TimeoutCommandsParams) error {
	commands, err := q.TimeoutCommands(ctx, arg)
	if err != nil {
		return fmt.Errorf("time out commands: %w", err)
	}
	for _, command := range commands {
		if err := recordFinished(ctx, q, audit, arg.ServerID, command, CommandTimeout); err != nil {
			return err
		}
	}
	return nil
}

// recordFinished writes the audit record of a finished command. Its actor is whoever
// gave the command, not whoever ended it.
func recordFinished(ctx context.Context, q *repository.Queries, audit *Audit, serverID uuid.UUID, command repository.TimeoutCommandsRow, status CommandStatus) error {
	result := AuditFailed
	if status == CommandSucceeded {
		result = AuditSuccess
	}
	return audit.Record(ctx, q, result, AuditEntry{
		Actor: &Actor{UserID: command.RequestedBy}, ServerID: &serverID, Action: auditCommandFinished,
		TargetType: auditTargetService, TargetID: &command.ServiceID,
		Metadata: map[string]any{
			"service_name": command.ServiceName, "action": command.Action, "command_id": command.ID, "status": status,
		},
	})
}
