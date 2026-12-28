package service

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
)

// RunState is the status of a service.
type RunState string

// Service states from docs/11-api-sozlesmesi.md. Only the backend sets StateMissing.
const (
	StateRunning    RunState = "running"
	StateStopped    RunState = "stopped"
	StateRestarting RunState = "restarting"
	StateUnhealthy  RunState = "unhealthy"
	StateMissing    RunState = "missing"
)

// Valid reports whether s is a known value.
func (s RunState) Valid() bool {
	switch s {
	case StateRunning, StateStopped, StateRestarting, StateUnhealthy, StateMissing:
		return true
	default:
		return false
	}
}

// up reports whether the container runs. An unhealthy one does, too.
func (s RunState) up() bool {
	return s == StateRunning || s == StateUnhealthy
}

// Kind tells what a service is.
type Kind string

// Service kinds.
const (
	KindContainer  Kind = "container"
	KindGameServer Kind = "game_server"
)

// Valid reports whether k is a known value.
func (k Kind) Valid() bool {
	return k == KindContainer || k == KindGameServer
}

// Services implements the list of services that agents report.
type Services struct {
	store *repository.Store
	clk   clock.Clock
	auth  *authz.Authorizer
}

// NewServices returns a Services service.
func NewServices(store *repository.Store, clk clock.Clock) *Services {
	return &Services{store: store, clk: clk, auth: authz.New(store)}
}

// ReportedService is one service in the list of an agent.
type ReportedService struct {
	ExternalRef   string // container name, the identity of the service
	Name          string
	Kind          Kind
	Image         string
	MemLimitBytes *int64
	GroupName     *string // Compose project, nil outside Compose
	Status        RunState
}

// Sync makes the services of the agent's server match reported, which is always the
// full list. A service that is not in it becomes missing but keeps its permissions
// and history in case it comes back.
func (s *Services) Sync(ctx context.Context, agent AgentPrincipal, reported []ReportedService) error {
	return s.store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := lockAgentServer(ctx, q, agent); err != nil {
			return err
		}
		now := s.clk.Now()
		stored, err := q.ListServiceStates(ctx, agent.ServerID)
		if err != nil {
			return fmt.Errorf("load services: %w", err)
		}
		gone := make(map[string]repository.ListServiceStatesRow, len(stored))
		for _, service := range stored {
			gone[service.ExternalRef] = service
		}
		for _, service := range reported {
			before := gone[service.ExternalRef]
			delete(gone, service.ExternalRef)
			id, err := q.SaveReportedService(ctx, reportedServiceParams(agent.ServerID, service, now))
			if err != nil {
				return fmt.Errorf("save service: %w", err)
			}
			if before.StopExpected && service.Status.up() {
				if err := clearOldStop(ctx, q, id, !RunState(before.Status).up()); err != nil {
					return err
				}
			}
			if err := recordState(ctx, q, id, before.Status, service.Status, now); err != nil {
				return err
			}
		}
		for _, service := range gone {
			if err := q.MarkServiceMissing(ctx, service.ID); err != nil {
				return fmt.Errorf("mark service missing: %w", err)
			}
			if err := recordState(ctx, q, service.ID, service.Status, StateMissing, now); err != nil {
				return err
			}
		}
		return nil
	})
}

// clearOldStop drops the mark of an expected stop from a service that runs, unless it is
// still being stopped. If it runs again, its next stop is not the one somebody asked for.
// If it never stopped, that is only certain once the time of the stop is over. This is
// decided here and not when it runs out, because the agent may be offline then.
func clearOldStop(ctx context.Context, q *repository.Queries, serviceID uuid.UUID, cameBack bool) error {
	last, err := q.GetLastStopStatus(ctx, serviceID)
	if err != nil {
		return fmt.Errorf("load last stop: %w", err)
	}
	if status := CommandStatus(last); status == CommandTimeout || (cameBack && status != CommandAcked) {
		return setStopExpected(ctx, q, serviceID, false)
	}
	return nil
}

// reportedServiceParams cleans the free texts instead of rejecting them, because one
// odd label must not keep the whole list from being updated.
func reportedServiceParams(serverID uuid.UUID, service ReportedService, now time.Time) repository.SaveReportedServiceParams {
	params := repository.SaveReportedServiceParams{
		ServerID:    serverID,
		ExternalRef: service.ExternalRef,
		Name:        cleanText(service.Name, maxAgentText).String,
		Kind:        string(service.Kind),
		Image:       cleanText(service.Image, maxAgentText).String,
		Status:      string(service.Status),
		Now:         now,
	}
	if params.Name == "" {
		params.Name = service.ExternalRef
	}
	if service.MemLimitBytes != nil {
		params.MemLimitBytes = pgtype.Int8{Int64: *service.MemLimitBytes, Valid: true}
	}
	if service.GroupName != nil {
		params.GroupName = cleanText(*service.GroupName, maxAgentText)
	}
	return params
}

// recordState writes a service event if the state changed. from is empty for a new
// service.
func recordState(ctx context.Context, q *repository.Queries, serviceID uuid.UUID, from string, to RunState, now time.Time) error {
	if from == string(to) {
		return nil
	}
	if err := q.CreateServiceEvent(ctx, repository.CreateServiceEventParams{
		ServiceID: serviceID, FromStatus: optionalText(from), ToStatus: string(to), OccurredAt: now,
	}); err != nil {
		return fmt.Errorf("record service event: %w", err)
	}
	return nil
}

// ManagedService is a service as one member sees it.
type ManagedService struct {
	repository.ListServicesRow
	Capabilities []authz.Permission
}

// ServicesFilter narrows a list of services. Zero values do not filter.
type ServicesFilter struct {
	Name   string // part of the name, case-insensitive
	Status RunState
	Kind   Kind
}

// List returns the services of the server by name, missing ones included.
func (s *Services) List(ctx context.Context, userID, serverID uuid.UUID, filter ServicesFilter) ([]ManagedService, error) {
	if err := s.auth.Can(ctx, userID, serverID, authz.ServiceView, nil); err != nil {
		return nil, err
	}
	return s.load(ctx, userID, repository.ListServicesParams{
		ServerID: serverID, NameQuery: filter.Name, Status: string(filter.Status), Kind: string(filter.Kind),
	})
}

// Get returns one service.
func (s *Services) Get(ctx context.Context, userID, serviceID uuid.UUID) (ManagedService, error) {
	service, err := getService(ctx, s.store.Queries, serviceID)
	if err != nil {
		return ManagedService{}, err
	}
	if err := s.auth.Can(ctx, userID, service.ServerID, authz.ServiceView, &serviceID); err != nil {
		return ManagedService{}, err
	}
	found, err := s.load(ctx, userID, repository.ListServicesParams{ServerID: service.ServerID, ID: &serviceID})
	if err != nil {
		return ManagedService{}, err
	}
	if len(found) == 0 {
		return ManagedService{}, apperr.ErrNotFound
	}
	return found[0], nil
}

func (s *Services) load(ctx context.Context, userID uuid.UUID, arg repository.ListServicesParams) ([]ManagedService, error) {
	rows, err := s.store.ListServices(ctx, arg)
	if err != nil {
		return nil, fmt.Errorf("load services: %w", err)
	}
	ids := make([]uuid.UUID, 0, len(rows))
	for _, row := range rows {
		ids = append(ids, row.ID)
	}
	capabilities, err := s.auth.ServiceCapabilities(ctx, userID, arg.ServerID, ids)
	if err != nil {
		return nil, err
	}
	out := make([]ManagedService, 0, len(rows))
	for _, row := range rows {
		out = append(out, ManagedService{ListServicesRow: row, Capabilities: capabilities[row.ID]})
	}
	return out, nil
}

// getService finds a service by id. It must be followed by a permission check on the
// server it belongs to.
func getService(ctx context.Context, q *repository.Queries, serviceID uuid.UUID) (repository.GetServiceRow, error) {
	service, err := q.GetService(ctx, serviceID)
	if errors.Is(err, pgx.ErrNoRows) {
		return repository.GetServiceRow{}, apperr.ErrNotFound
	}
	if err != nil {
		return repository.GetServiceRow{}, fmt.Errorf("load service: %w", err)
	}
	return service, nil
}
