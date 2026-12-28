package docker

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"time"

	"github.com/moby/moby/api/types/events"
	"github.com/moby/moby/client"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
)

const (
	// syncInterval is fixed by docs/03-mimari.md.
	syncInterval = 60 * time.Second
	// eventWindow is how long events are collected before a list is sent.
	eventWindow = time.Second
)

const (
	dockerProblem  = "docker is not reachable, retrying"
	backendProblem = "service list was not delivered, retrying"
)

// Sync returns a task that sends the full list of labeled containers at the
// start, after every change and every 60 seconds. While Docker is not reachable
// it sends nothing, not even an empty list.
func Sync(engine Engine, clk clock.Clock, logger *slog.Logger) session.Task {
	return func(ctx context.Context, backend *api.AgentClient) error {
		s := syncer{engine: engine, clock: clk, logger: logger, backend: backend}
		for {
			problem, err := s.follow(ctx)
			switch {
			case ctx.Err() != nil:
				return ctx.Err()
			case api.IsRevoked(err):
				return err
			case problem != s.problem:
				logger.Warn(problem, "error", err)
			}
			s.problem, s.synced = problem, false
			if err := clock.Sleep(ctx, clk, s.backoff.Next()); err != nil {
				return err
			}
		}
	}
}

type syncer struct {
	engine  Engine
	clock   clock.Clock
	logger  *slog.Logger
	backend *api.AgentClient

	backoff api.Backoff
	synced  bool   // the last list was delivered
	problem string // already logged, empty when everything works
}

// follow subscribes to Docker events and keeps the backend up to date until
// something fails. It returns which side failed and why.
func (s *syncer) follow(ctx context.Context) (problem string, err error) {
	ctx, cancel := context.WithCancel(ctx) // ends the subscription
	defer cancel()

	// The stream stays open, so only the time until Docker answers is limited.
	opening := time.AfterFunc(requestTimeout, cancel)
	// Subscribing before listing means that no change is lost in between.
	stream := s.engine.Events(ctx, client.EventsListOptions{Filters: eventFilter()})
	if !opening.Stop() {
		return dockerProblem, errors.New("docker did not open the event stream in time")
	}

	for {
		services, err := Services(ctx, s.engine)
		if err != nil {
			return dockerProblem, err
		}
		if err := s.backend.PutServices(ctx, services); err != nil {
			return backendProblem, err
		}
		if !s.synced {
			s.logger.Info("service list delivered", "services", len(services))
		}
		s.synced, s.problem = true, ""

		if err := s.wait(ctx, stream); err != nil {
			return dockerProblem, err
		}
		// Not earlier: if only the event stream was broken, a list would
		// otherwise be sent every second or two.
		s.backoff.Reset()
	}
}

// wait returns nil when the next list is due: after 60 seconds, or one second
// after the first change. The window is not extended by further events, which
// could delay the list for as long as a container keeps crashing.
func (s *syncer) wait(ctx context.Context, stream client.EventsResult) error {
	interval := s.clock.NewTimer(syncInterval)
	defer interval.Stop()
next:
	select {
	case <-ctx.Done():
		return ctx.Err()
	case err := <-stream.Err:
		return fmt.Errorf("event stream ended: %w", err)
	case <-interval.C:
		return nil
	case m := <-stream.Messages:
		if !s.relevant(m) {
			goto next
		}
	}

	window := s.clock.NewTimer(eventWindow)
	defer window.Stop()
	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case err := <-stream.Err:
			return fmt.Errorf("event stream ended: %w", err)
		case <-window.C:
			return nil
		case <-stream.Messages:
		}
	}
}

// relevant leaves out events of containers that are not shared, so that they do
// not cause a list every time they restart.
func (s *syncer) relevant(m events.Message) bool {
	attributes := m.Actor.Attributes
	name := attributes["name"]
	if name == "" || enabled(attributes) {
		return true
	}
	names, err := sharedNames(s.engine)
	// A list that cannot be read is reported by the next Services call.
	return err != nil || names[name] || names[strings.TrimPrefix(attributes["oldName"], "/")]
}

// eventFilter selects the events of containers that can change the
// list. The rest has to stay out, because every run of a health check emits
// exec events. Docker compares names by prefix as soon as health_status is
// among them, which makes it match "health_status: unhealthy".
func eventFilter() client.Filters {
	return make(client.Filters).Add("type", string(events.ContainerEventType)).Add("event",
		string(events.ActionCreate),
		string(events.ActionStart),
		string(events.ActionRestart),
		string(events.ActionStop),
		string(events.ActionDie),
		string(events.ActionPause),
		string(events.ActionUnPause),
		string(events.ActionRename),
		string(events.ActionUpdate),
		string(events.ActionDestroy),
		string(events.ActionHealthStatus),
	)
}
