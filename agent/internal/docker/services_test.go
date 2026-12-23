package docker_test

import (
	"context"
	"encoding/json"
	"errors"
	"maps"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/containerd/errdefs"
	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/client"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/dockertest"
)

func testContext(t *testing.T) context.Context {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	t.Cleanup(cancel)
	return ctx
}

// labels returns the enable label and the given ones.
func labels(keysAndValues ...string) map[string]string {
	all := maps.Clone(dockertest.Labels)
	for pair := range slices.Chunk(keysAndValues, 2) {
		all[pair[0]] = pair[1]
	}
	return all
}

func TestStatusMapping(t *testing.T) {
	tests := []struct {
		state  container.ContainerState
		health container.HealthStatus
		want   api.ServiceStatus
	}{
		{container.StateRunning, "", api.ServiceRunning},
		{container.StateRunning, container.NoHealthcheck, api.ServiceRunning},
		{container.StateRunning, container.Starting, api.ServiceRunning},
		{container.StateRunning, container.Healthy, api.ServiceRunning},
		{container.StateRunning, container.Unhealthy, api.ServiceUnhealthy},
		{container.StateRestarting, "", api.ServiceRestarting},
		{container.StateRestarting, container.Unhealthy, api.ServiceRestarting},
		{container.StateCreated, "", api.ServiceStopped},
		{container.StateExited, "", api.ServiceStopped},
		{container.StatePaused, "", api.ServiceStopped},
		{container.StateDead, "", api.ServiceStopped},
		// Docker keeps the last health of a stopped container.
		{container.StateExited, container.Unhealthy, api.ServiceStopped},
		// Not in the table of docs/moduller/telemetri.md.
		{container.StateRemoving, "", api.ServiceStopped},
	}
	for _, tt := range tests {
		t.Run(string(tt.state)+"/"+string(tt.health), func(t *testing.T) {
			engine := dockertest.New(t, dockertest.Container{Name: "app", Labels: dockertest.Labels, State: tt.state, Health: tt.health})
			services, err := docker.Services(testContext(t), engine)
			if err != nil || len(services) != 1 {
				t.Fatalf("services = %v, error %v", services, err)
			}
			if services[0].Status != tt.want {
				t.Errorf("status = %s, want %s", services[0].Status, tt.want)
			}
		})
	}
}

func TestServiceFields(t *testing.T) {
	tests := []struct {
		name      string
		container dockertest.Container
		want      string
	}{
		{
			"defaults",
			dockertest.Container{Name: "jellyfin", Image: "jellyfin/jellyfin", State: container.StateRunning, Labels: labels()},
			`{"external_ref":"jellyfin","name":"jellyfin","kind":"container","image":"jellyfin/jellyfin","mem_limit_bytes":null,"status":"running"}`,
		},
		{
			"all labels and a limit",
			dockertest.Container{
				Name: "minecraft", Image: "itzg/minecraft-server", Memory: 2 << 30, State: container.StateExited,
				Labels: labels("serverhelm.name", " Survival Dünyası ", "serverhelm.kind", "game_server"),
			},
			`{"external_ref":"minecraft","name":"Survival Dünyası","kind":"game_server","image":"itzg/minecraft-server","mem_limit_bytes":2147483648,"status":"stopped"}`,
		},
		{
			"unusable labels",
			dockertest.Container{
				Name: "web", Image: "web:1", Memory: -1, State: container.StateRunning,
				Labels: labels("serverhelm.name", " ", "serverhelm.kind", "database"),
			},
			`{"external_ref":"web","name":"web","kind":"container","image":"web:1","mem_limit_bytes":null,"status":"running"}`,
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			services, err := docker.Services(testContext(t), dockertest.New(t, tt.container))
			if err != nil || len(services) != 1 {
				t.Fatalf("services = %v, error %v", services, err)
			}
			got, err := json.Marshal(services[0])
			if err != nil {
				t.Fatal(err)
			}
			if string(got) != tt.want {
				t.Errorf("service = %s\nwant      %s", got, tt.want)
			}
		})
	}
}

// The fake ignores the label filter, so this covers the agent's own check.
func TestOnlyLabeledContainersAreTouched(t *testing.T) {
	engine := dockertest.New(t,
		dockertest.Container{Name: "visible", Labels: labels(), State: container.StateExited},
		dockertest.Container{Name: "no-labels", State: container.StateRunning},
		dockertest.Container{Name: "disabled", Labels: map[string]string{"serverhelm.enable": "false"}, State: container.StateRunning},
		dockertest.Container{Name: "other-case", Labels: map[string]string{"serverhelm.enable": "True"}, State: container.StateRunning},
		dockertest.Container{Name: "named-only", Labels: map[string]string{"serverhelm.name": "x"}, State: container.StateRunning},
	)
	services, err := docker.Services(testContext(t), engine)
	if err != nil || len(services) != 1 || services[0].ExternalRef != "visible" {
		t.Errorf("services = %v, error %v", services, err)
	}
	if got := engine.Inspected(); !slices.Equal(got, []string{"visible"}) {
		t.Errorf("inspected %v", got)
	}
}

func TestNoLabeledContainerIsAnEmptyList(t *testing.T) {
	services, err := docker.Services(testContext(t), dockertest.New(t))
	if err != nil || services == nil || len(services) != 0 {
		t.Errorf("services = %#v, error %v", services, err)
	}
}

// "docker compose up" gives a container that replaces another one a temporary
// name until the old one has stopped.
func TestComposeReplacementIsNotReported(t *testing.T) {
	replacement := labels("com.docker.compose.replace", "minecraft")
	engine := dockertest.New(t,
		dockertest.Container{Name: "minecraft", Labels: labels(), State: container.StateRunning},
		dockertest.Container{Name: "2e42d1e19506_minecraft", Labels: replacement, State: container.StateCreated},
		dockertest.Container{Name: "2e42d1e19506_chosen", Labels: labels(), State: container.StateRunning},
	)
	want := func(refs ...string) {
		t.Helper()
		services, err := docker.Services(testContext(t), engine)
		var got []string
		for _, s := range services {
			got = append(got, s.ExternalRef)
		}
		if err != nil || !slices.Equal(got, refs) {
			t.Errorf("services = %v, error %v; want %v", got, err, refs)
		}
	}
	want("2e42d1e19506_chosen", "minecraft")

	// An interrupted "docker compose up" can leave it behind. Once somebody
	// starts it, it is a container like any other.
	engine.Set(dockertest.Container{Name: "2e42d1e19506_minecraft", Labels: replacement, State: container.StateRunning})
	want("2e42d1e19506_chosen", "2e42d1e19506_minecraft", "minecraft")

	engine.Remove("2e42d1e19506_minecraft")
	engine.Set(dockertest.Container{Name: "minecraft", Labels: replacement, State: container.StateRunning})
	want("2e42d1e19506_chosen", "minecraft")
}

// failingInspect answers the inspection of one container with an error.
type failingInspect struct {
	docker.Engine
	id  string
	err error
}

func (f failingInspect) ContainerInspect(ctx context.Context, id string, options client.ContainerInspectOptions) (client.ContainerInspectResult, error) {
	if id == f.id {
		return client.ContainerInspectResult{}, f.err
	}
	return f.Engine.ContainerInspect(ctx, id, options)
}

func TestInspectErrors(t *testing.T) {
	engine := failingInspect{id: "id-of-b", Engine: dockertest.New(t,
		dockertest.Container{Name: "a", Labels: labels(), State: container.StateRunning},
		dockertest.Container{Name: "b", Labels: labels(), State: container.StateRunning},
	)}

	engine.err = errdefs.ErrNotFound // removed after it was listed
	services, err := docker.Services(testContext(t), engine)
	if err != nil || len(services) != 1 || services[0].ExternalRef != "a" {
		t.Errorf("container that is gone: services = %v, error %v", services, err)
	}

	// A shorter list would mark the container as missing.
	engine.err = errors.New("internal error")
	if services, err := docker.Services(testContext(t), engine); !errors.Is(err, engine.err) || services != nil {
		t.Errorf("container that cannot be read: services = %v, error %v", services, err)
	}
}

func TestUnusableDockerHost(t *testing.T) {
	for _, host := range []string{"", "/var/run/docker.sock", "unix://", "ssh://user@example.test", "http://localhost:1", "tcp://a b", "unix:///" + strings.Repeat("x", 200)} {
		engine := docker.New(host)
		if services, err := docker.Services(testContext(t), engine); err == nil || services != nil {
			t.Errorf("%q: services = %v, error %v", host, services, err)
		}
		if err := <-engine.Events(testContext(t), client.EventsListOptions{}).Err; err == nil {
			t.Errorf("%q: the event stream reported no error", host)
		}
	}
}
