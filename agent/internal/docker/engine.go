// Package docker reports the labeled containers of a Docker Engine to the
// backend. Containers without the label serverhelm.enable=true are never
// inspected, reported or logged.
package docker

import (
	"context"
	"errors"
	"strings"

	"github.com/moby/moby/client"
)

// Engine is the part of the official Docker client that the agent uses.
// *client.Client implements it; tests use package dockertest.
//
// An inspected container includes its environment variables, so results must
// never be logged.
type Engine interface {
	ContainerList(ctx context.Context, options client.ContainerListOptions) (client.ContainerListResult, error)
	ContainerInspect(ctx context.Context, containerID string, options client.ContainerInspectOptions) (client.ContainerInspectResult, error)
	Events(ctx context.Context, options client.EventsListOptions) client.EventsResult
}

// New returns an engine for the address in DOCKER_HOST. It does not connect
// yet. With an unusable address every call fails, just as if Docker was not
// running, because the agent has to go on without Docker in both cases.
func New(host string) Engine {
	engine, err := connect(host)
	if err != nil {
		return unusable{err}
	}
	return engine
}

func connect(host string) (*client.Client, error) {
	// The client itself treats every unknown scheme, such as ssh, as TCP.
	if !strings.HasPrefix(host, "unix://") && !strings.HasPrefix(host, "tcp://") {
		return nil, errors.New("DOCKER_HOST must begin with unix:// or tcp://")
	}
	return client.New(client.WithHost(host))
}

// unusable is an engine without a valid address.
type unusable struct {
	err error
}

func (u unusable) ContainerList(context.Context, client.ContainerListOptions) (client.ContainerListResult, error) {
	return client.ContainerListResult{}, u.err
}

func (u unusable) ContainerInspect(context.Context, string, client.ContainerInspectOptions) (client.ContainerInspectResult, error) {
	return client.ContainerInspectResult{}, u.err
}

func (u unusable) Events(context.Context, client.EventsListOptions) client.EventsResult {
	errs := make(chan error, 1)
	errs <- u.err
	return client.EventsResult{Err: errs}
}
