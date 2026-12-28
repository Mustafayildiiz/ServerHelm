package main

import (
	"context"
	"fmt"
	"path/filepath"
	"slices"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
)

// shared is the list of the owner. It is next to agent.env, where only root can
// write.
func (a *app) shared() docker.List {
	return docker.List(filepath.Join(filepath.Dir(a.configFile), "services"))
}

func (a *app) engine(env *environment) docker.Engine {
	return docker.WithList(a.docker(env.config.DockerHost), a.shared())
}

// containers returns every container and the list, or explains why it cannot.
func (a *app) containers(ctx context.Context, env *environment) ([]docker.Item, map[string]bool, bool) {
	names, err := a.shared().Names()
	if err != nil {
		a.stderr.Fail("Liste okunamadı: " + string(a.shared()))
		return nil, nil, false
	}
	items, err := docker.All(ctx, a.docker(env.config.DockerHost))
	if err != nil {
		a.stderr.Fail("Docker'a ulaşılamıyor. Komutu sudo ile çalıştır.")
		return nil, nil, false
	}
	return items, names, true
}

func (a *app) list(ctx context.Context, env *environment) int {
	items, names, ok := a.containers(ctx, env)
	if !ok {
		return exitFailed
	}
	if len(items) == 0 {
		a.stdout.Println("Konteyner yok.")
		return exitOK
	}
	width := len("AD")
	for _, item := range items {
		width = max(width, len(item.Name))
	}
	fmt.Fprintf(a.stdout, "%-*s  %-10s  %s\n", width, "AD", "DURUM", "TELEFONDA")
	for _, item := range items {
		visible := "hayır"
		switch {
		case item.Labeled:
			visible = "evet (etiket)"
		case names[item.Name]:
			visible = "evet (add)"
		}
		fmt.Fprintf(a.stdout, "%-*s  %-10s  %s\n", width, item.Name, item.State, visible)
	}
	return exitOK
}

func (a *app) add(ctx context.Context, env *environment) int {
	items, names, ok := a.containers(ctx, env)
	if !ok {
		return exitFailed
	}
	i := slices.IndexFunc(items, func(item docker.Item) bool { return item.Name == env.name })
	switch {
	case i < 0:
		a.stderr.Fail("Konteyner bulunamadı: " + env.name + ". Adları görmek için: sudo serverhelm-agent list")
		return exitFailed
	case items[i].Labeled:
		a.stdout.Println(env.name + " etiketli olduğu için zaten görünüyor.")
		return exitOK
	case names[env.name]:
		a.stdout.Println(env.name + " zaten ekli.")
		return exitOK
	}
	names[env.name] = true
	if !a.save(names) {
		return exitFailed
	}
	a.stdout.Println("✓ " + env.name + " eklendi. Telefonda en geç 1 dakika içinde görünür.")
	return exitOK
}

// remove also works for a container that no longer exists.
func (a *app) remove(ctx context.Context, env *environment) int {
	items, names, ok := a.containers(ctx, env)
	if !ok {
		return exitFailed
	}
	labeled := slices.ContainsFunc(items, func(item docker.Item) bool { return item.Name == env.name && item.Labeled })
	if !names[env.name] {
		if labeled {
			a.stderr.Fail(env.name + " etiketle paylaşılmış. Kaldırmak için serverhelm.enable etiketini sil.")
		} else {
			a.stderr.Fail(env.name + " listede yok.")
		}
		return exitFailed
	}
	delete(names, env.name)
	if !a.save(names) {
		return exitFailed
	}
	if labeled {
		a.stdout.Println("✓ " + env.name + " listeden çıkarıldı. Etiketi olduğu için görünmeye devam eder.")
		return exitOK
	}
	a.stdout.Println("✓ " + env.name + " listeden çıkarıldı.")
	return exitOK
}

func (a *app) save(names map[string]bool) bool {
	if err := a.shared().Save(names); err != nil {
		a.stderr.Fail("Liste yazılamadı: " + string(a.shared()) + ". Komutu sudo ile çalıştır.")
		return false
	}
	return true
}
