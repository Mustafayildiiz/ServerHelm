package docker

import (
	"context"
	"fmt"
	"regexp"
	"strings"
	"time"

	"github.com/containerd/errdefs"
	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/client"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

// Labels of docs/moduller/telemetri.md.
const (
	labelEnable = "serverhelm.enable"
	labelName   = "serverhelm.name"
	labelKind   = "serverhelm.kind"
	// Set by Docker Compose on every container it creates.
	labelProject = "com.docker.compose.project"
)

// requestTimeout bounds the work for one list.
const requestTimeout = 15 * time.Second

// Services returns every shared container: labeled or in the list. If one of them cannot be read the
// whole call fails, because the backend marks services that are left out as
// missing.
func Services(ctx context.Context, engine Engine) ([]api.AgentService, error) {
	ctx, cancel := context.WithTimeout(ctx, requestTimeout)
	defer cancel()

	// Without the list nothing may be sent: the backend would mark the added
	// services as missing.
	names, err := sharedNames(engine)
	if err != nil {
		return nil, err
	}
	// Docker cannot filter by "label or name", so the choice is made here.
	list, err := engine.ContainerList(ctx, client.ContainerListOptions{All: true})
	if err != nil {
		return nil, fmt.Errorf("list containers: %w", err)
	}
	services := []api.AgentService{}
	for _, summary := range list.Items {
		if !enabled(summary.Labels) && !names[summaryName(summary.Names)] {
			continue
		}
		result, err := engine.ContainerInspect(ctx, summary.ID, client.ContainerInspectOptions{})
		if errdefs.IsNotFound(err) {
			continue // removed since it was listed
		}
		if err != nil {
			return nil, fmt.Errorf("inspect container: %w", err)
		}
		if service, ok := toService(result.Container, names); ok {
			services = append(services, service)
		}
	}
	return services, nil
}

func enabled(labels map[string]string) bool {
	return labels[labelEnable] == "true"
}

// toService returns false for a container that must not be reported.
func toService(c container.InspectResponse, names map[string]bool) (api.AgentService, bool) {
	if c.Config == nil || c.State == nil {
		return api.AgentService{}, false
	}
	labels := c.Config.Labels
	containerName := strings.TrimPrefix(c.Name, "/")
	if !enabled(labels) && !names[containerName] {
		return api.AgentService{}, false
	}
	if c.State.Status == container.StateCreated && isComposeReplacement(containerName, labels) {
		return api.AgentService{}, false
	}

	service := api.AgentService{
		// The ID changes when the container is created again, the name does not.
		ExternalRef: containerName,
		Name:        containerName,
		Kind:        api.KindContainer,
		Image:       c.Config.Image,
		GroupName:   labels[labelProject],
		Status:      status(c.State),
	}
	if name := strings.TrimSpace(labels[labelName]); name != "" {
		service.Name = name
	}
	if labels[labelKind] == string(api.KindGameServer) {
		service.Kind = api.KindGameServer
	}
	if c.HostConfig != nil && c.HostConfig.Memory > 0 {
		service.MemLimitBytes = &c.HostConfig.Memory
	}
	return service, true
}

// status maps the Docker state as docs/moduller/telemetri.md defines it.
func status(state *container.State) api.ServiceStatus {
	switch state.Status {
	case container.StateRunning:
		if state.Health != nil && state.Health.Status == container.Unhealthy {
			return api.ServiceUnhealthy
		}
		return api.ServiceRunning
	case container.StateRestarting:
		return api.ServiceRestarting
	default:
		// created, exited, paused and dead; also removing, which is not in the
		// table and lasts only until the container is gone.
		return api.ServiceStopped
	}
}

var composeReplacementName = regexp.MustCompile(`^[0-9a-f]{12}_`)

// isComposeReplacement reports whether a container that was never started is
// about to replace another one. "docker compose up" calls it "<12 hex
// digits>_<name>" until the old container has stopped. Since the name
// identifies a service, the backend would keep the temporary one as a removed
// service forever.
func isComposeReplacement(name string, labels map[string]string) bool {
	_, replaces := labels["com.docker.compose.replace"]
	return replaces && composeReplacementName.MatchString(name)
}
