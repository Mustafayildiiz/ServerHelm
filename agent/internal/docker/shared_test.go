package docker_test

import (
	"errors"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/api/types/events"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/dockertest"
)

func listWith(t *testing.T, content string) docker.List {
	t.Helper()
	path := filepath.Join(t.TempDir(), "services")
	if err := os.WriteFile(path, []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}
	return docker.List(path)
}

func plain(name string, state container.ContainerState) dockertest.Container {
	return dockertest.Container{Name: name, State: state}
}

func TestListedContainerIsSharedUntilRemoved(t *testing.T) {
	fake := dockertest.New(t, plain("web", container.StateRunning), plain("private", container.StateRunning))
	list := listWith(t, "# comment\nweb\n")
	engine := docker.WithList(fake, list)

	services, err := docker.Services(testContext(t), engine)
	if err != nil || len(services) != 1 || services[0].ExternalRef != "web" {
		t.Fatalf("services = %v, error %v", services, err)
	}
	if slices.Contains(fake.Inspected(), "private") {
		t.Errorf("a container that is not shared was inspected: %v", fake.Inspected())
	}
	if _, err := docker.Find(testContext(t), engine, "web"); err != nil {
		t.Errorf("a listed container: %v", err)
	}
	if _, err := docker.Find(testContext(t), engine, "private"); !errors.Is(err, docker.ErrNotLabeled) {
		t.Errorf("an unlisted container: %v", err)
	}

	// Without a restart of the agent.
	if err := list.Save(map[string]bool{}); err != nil {
		t.Fatal(err)
	}
	if _, err := docker.Find(testContext(t), engine, "web"); !errors.Is(err, docker.ErrNotLabeled) {
		t.Errorf("after remove: %v", err)
	}
}

func TestBrokenListSharesNothingNew(t *testing.T) {
	fake := dockertest.New(t, plain("web", container.StateRunning), app(container.StateRunning))
	engine := docker.WithList(fake, listWith(t, "web\n../etc\n"))

	if services, err := docker.Services(testContext(t), engine); err == nil || services != nil {
		t.Errorf("services = %v, error %v; want no list at all", services, err)
	}
	if _, err := docker.Find(testContext(t), engine, "web"); !errors.Is(err, docker.ErrNotLabeled) {
		t.Errorf("unlabeled: %v", err)
	}
	if _, err := docker.Find(testContext(t), engine, "app"); err != nil {
		t.Errorf("labeled: %v", err)
	}
}

func TestEventOfAListedContainerSendsTheList(t *testing.T) {
	fake, backend := dockertest.New(t, plain("web", container.StateRunning), plain("private", container.StateRunning)), newBackend(t)
	st := startSync(t, docker.WithList(fake, listWith(t, "web\n")), backend.URL())
	wantState(t, backend, "running")
	st.waitFor(idle)

	fake.EmitFor(events.ActionDie, "private") // not shared, no list
	fake.Set(plain("web", container.StateExited))
	fake.EmitFor(events.ActionDie, "web")
	st.advance(collecting, time.Second)
	wantState(t, backend, "stopped")
	st.waitFor(idle)
	wantNoList(t, backend)
	st.finish(fake)
}

func TestGroupIsTheComposeProject(t *testing.T) {
	labeled := app(container.StateRunning)
	labeled.Name = "compose"
	labeled.Labels = map[string]string{"serverhelm.enable": "true", "com.docker.compose.project": "media"}
	added := plain("added", container.StateRunning)
	added.Labels = map[string]string{"com.docker.compose.project": "media"}
	fake := dockertest.New(t, labeled, added, plain("single", container.StateRunning))

	services, err := docker.Services(testContext(t), docker.WithList(fake, listWith(t, "added\nsingle\n")))
	if err != nil {
		t.Fatal(err)
	}
	got := map[string]string{}
	for _, s := range services {
		got[s.ExternalRef] = s.GroupName
	}
	if want := map[string]string{"compose": "media", "added": "media", "single": ""}; !maps.Equal(got, want) {
		t.Errorf("groups = %v, want %v", got, want)
	}
}
