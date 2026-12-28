package main

import (
	"strings"
	"testing"

	"github.com/moby/moby/api/types/container"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/dockertest"
)

func TestAddListRemove(t *testing.T) {
	var stdout, stderr apitest.Output
	a := newApp(t, &stdout, &stderr, map[string]string{"SERVERHELM_URL": "http://localhost:1"})
	engine := dockertest.New(t,
		dockertest.Container{Name: "jellyfin", State: container.StateRunning},
		dockertest.Container{Name: "web", Labels: dockertest.Labels, State: container.StateExited},
	)
	a.docker = func(string) docker.Engine { return engine }

	run := func(code int, want string, args ...string) {
		t.Helper()
		beforeOut, beforeErr := len(stdout.String()), len(stderr.String())
		if got := a.run(testContext(t), args); got != code {
			t.Errorf("%v returned %d, want %d", args, got, code)
		}
		printed := stdout.String()[beforeOut:] + stderr.String()[beforeErr:]
		if !strings.Contains(printed, want) {
			t.Errorf("%v printed %q, want %q", args, printed, want)
		}
	}
	run(exitOK, "jellyfin  running     hayır", "list")
	run(exitFailed, "Konteyner bulunamadı: yok.", "add", "yok")
	run(exitOK, "✓ jellyfin eklendi.", "add", "jellyfin")
	run(exitOK, "jellyfin zaten ekli.", "add", "jellyfin")
	run(exitOK, "etiketli olduğu için", "add", "web")
	run(exitOK, "jellyfin  running     evet (add)", "list")
	run(exitOK, "web       exited      evet (etiket)", "list")
	run(exitFailed, "web etiketle paylaşılmış.", "remove", "web")
	run(exitOK, "✓ jellyfin listeden çıkarıldı.", "remove", "jellyfin")
	run(exitFailed, "jellyfin listede yok.", "remove", "jellyfin")
	run(exitUsage, "Kullanım:", "add")
	run(exitUsage, "Kullanım:", "add", "a", "b")
}
