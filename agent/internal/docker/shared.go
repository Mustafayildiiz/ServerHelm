package docker

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/moby/moby/client"
)

// List is the path of the file in which the owner of the server shares
// containers that have no label, one name per line (K-76). Root writes it and
// the agent only reads it. A missing file is an empty list.
type List string

// Names returns the names in the file.
func (l List) Names() (map[string]bool, error) {
	names := map[string]bool{}
	if l == "" {
		return names, nil
	}
	content, err := os.ReadFile(string(l))
	if errors.Is(err, fs.ErrNotExist) {
		return names, nil
	}
	if err != nil {
		return nil, fmt.Errorf("read shared containers: %w", err)
	}
	for _, line := range strings.Split(string(content), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		if !containerName.MatchString(line) {
			return nil, fmt.Errorf("read shared containers: %s holds an invalid name", l)
		}
		names[line] = true
	}
	return names, nil
}

// Save replaces the file. Everybody may read it, it holds only names.
func (l List) Save(names map[string]bool) (err error) {
	sorted := make([]string, 0, len(names))
	for name := range names {
		sorted = append(sorted, name)
	}
	slices.Sort(sorted)

	f, err := os.CreateTemp(filepath.Dir(string(l)), ".services-*")
	if err != nil {
		return fmt.Errorf("save shared containers: %w", err)
	}
	defer func() {
		if err != nil {
			_ = f.Close()
			_ = os.Remove(f.Name())
		}
	}()
	content := ""
	for _, name := range sorted {
		content += name + "\n"
	}
	if _, err := f.WriteString(content); err != nil {
		return fmt.Errorf("save shared containers: %w", err)
	}
	if err := f.Chmod(0o644); err != nil {
		return fmt.Errorf("save shared containers: %w", err)
	}
	if err := f.Sync(); err != nil {
		return fmt.Errorf("save shared containers: %w", err)
	}
	if err := f.Close(); err != nil {
		return fmt.Errorf("save shared containers: %w", err)
	}
	if err := os.Rename(f.Name(), string(l)); err != nil {
		return fmt.Errorf("save shared containers: %w", err)
	}
	return nil
}

// shared is an engine that carries the list of the owner.
type shared struct {
	Engine
	list List
}

// WithList returns an engine for which the containers in the list are visible
// like labeled ones. The list is read again every time it is needed.
func WithList(engine Engine, list List) Engine {
	return shared{engine, list}
}

func sharedNames(engine Engine) (map[string]bool, error) {
	if s, ok := engine.(shared); ok {
		return s.list.Names()
	}
	return nil, nil
}

// Item is a container as the owner of the server sees it.
type Item struct {
	Name    string
	State   string
	Labeled bool
}

// All returns every container, shared or not, sorted by name. It is for the
// owner at the terminal and never sent anywhere.
func All(ctx context.Context, engine Engine) ([]Item, error) {
	ctx, cancel := context.WithTimeout(ctx, requestTimeout)
	defer cancel()
	list, err := engine.ContainerList(ctx, client.ContainerListOptions{All: true})
	if err != nil {
		return nil, fmt.Errorf("list containers: %w", err)
	}
	items := []Item{}
	for _, c := range list.Items {
		items = append(items, Item{Name: summaryName(c.Names), State: string(c.State), Labeled: enabled(c.Labels)})
	}
	slices.SortFunc(items, func(a, b Item) int { return strings.Compare(a.Name, b.Name) })
	return items, nil
}

// summaryName picks the own name among those Docker lists; links add names
// with a second slash.
func summaryName(names []string) string {
	for _, name := range names {
		if name = strings.TrimPrefix(name, "/"); !strings.Contains(name, "/") {
			return name
		}
	}
	return ""
}
