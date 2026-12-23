// Package config reads the agent settings described in
// docs/12-kurulum-ve-yayin.md.
package config

import (
	"bufio"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"strings"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

// DefaultFile is the settings file written by the install script. The agent
// reads it itself, because "sudo serverhelm-agent pair" does not see the
// environment of the systemd service.
const DefaultFile = "/etc/serverhelm/agent.env"

// Names of the settings in the environment and in the settings file.
const (
	KeyServerURL  = "SERVERHELM_URL"
	KeyStateDir   = "STATE_DIR"
	KeyDiskPath   = "DISK_PATH"
	KeyDockerHost = "DOCKER_HOST"
)

// ErrMissingURL means that SERVERHELM_URL is not set anywhere.
var ErrMissingURL = errors.New(KeyServerURL + " is not set")

// ErrUnreadableFile means that the settings file exists but cannot be read.
var ErrUnreadableFile = errors.New("settings file cannot be read")

// Config holds the agent settings.
type Config struct {
	ServerURL  string
	StateDir   string
	DiskPath   string
	DockerHost string
}

// Load resolves every setting in the order flag, environment variable, settings
// file, default. An empty value counts as not set. flags maps the Key constants
// to command line values, and lookupEnv is usually os.LookupEnv.
//
// The error wraps ErrMissingURL, ErrUnreadableFile or api.ErrInvalidURL.
func Load(flags map[string]string, lookupEnv func(string) (string, bool), file string) (Config, error) {
	fromFile, err := readFile(file)
	if err != nil {
		return Config{}, fmt.Errorf("%w: %w", ErrUnreadableFile, err)
	}
	get := func(key, def string) string {
		if v := flags[key]; v != "" {
			return v
		}
		if v, ok := lookupEnv(key); ok && v != "" {
			return v
		}
		if v := fromFile[key]; v != "" {
			return v
		}
		return def
	}

	cfg := Config{
		ServerURL:  get(KeyServerURL, ""),
		StateDir:   get(KeyStateDir, "/var/lib/serverhelm"),
		DiskPath:   get(KeyDiskPath, "/"),
		DockerHost: get(KeyDockerHost, "unix:///var/run/docker.sock"),
	}
	if cfg.ServerURL == "" {
		return Config{}, ErrMissingURL
	}
	if _, err := api.ParseURL(cfg.ServerURL); err != nil {
		return Config{}, fmt.Errorf("%s: %w", KeyServerURL, err)
	}
	return cfg, nil
}

// readFile returns the settings in path. A missing file has no settings.
func readFile(path string) (map[string]string, error) {
	f, err := os.Open(path)
	if errors.Is(err, fs.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	defer f.Close()
	return parse(f)
}

// parse reads KEY=VALUE lines. Blank lines, "#" comments, an "export " prefix
// and quotes around the value are allowed; other lines are ignored.
func parse(r io.Reader) (map[string]string, error) {
	values := make(map[string]string)
	scanner := bufio.NewScanner(r)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if strings.HasPrefix(line, "#") {
			continue
		}
		key, value, ok := strings.Cut(strings.TrimPrefix(line, "export "), "=")
		if !ok {
			continue
		}
		values[strings.TrimSpace(key)] = unquote(strings.TrimSpace(value))
	}
	return values, scanner.Err()
}

func unquote(v string) string {
	if len(v) >= 2 && v[0] == v[len(v)-1] && (v[0] == '"' || v[0] == '\'') {
		return v[1 : len(v)-1]
	}
	return v
}
