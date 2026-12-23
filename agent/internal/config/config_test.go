package config

import (
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

func env(values map[string]string) func(string) (string, bool) {
	return func(key string) (string, bool) {
		v, ok := values[key]
		return v, ok
	}
}

func writeFile(t *testing.T, content string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "agent.env")
	if err := os.WriteFile(path, []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestLoadDefaults(t *testing.T) {
	missing := filepath.Join(t.TempDir(), "agent.env")
	got, err := Load(nil, env(map[string]string{KeyServerURL: "https://example.test"}), missing)
	if err != nil {
		t.Fatal(err)
	}
	want := Config{
		ServerURL:  "https://example.test",
		StateDir:   "/var/lib/serverhelm",
		DiskPath:   "/",
		DockerHost: "unix:///var/run/docker.sock",
	}
	if got != want {
		t.Errorf("got %+v, want %+v", got, want)
	}
}

func TestLoadPriority(t *testing.T) {
	keys := []string{KeyServerURL, KeyStateDir, KeyDiskPath, KeyDockerHost}
	values := func(source string) map[string]string {
		m := make(map[string]string)
		for _, k := range keys {
			m[k] = "https://" + source + ".test/" + k
		}
		return m
	}
	file := ""
	for k, v := range values("file") {
		file += k + "=" + v + "\n"
	}
	path := writeFile(t, file)

	emptied := map[string]string{KeyServerURL: "", KeyStateDir: "", KeyDiskPath: "", KeyDockerHost: ""}
	tests := []struct {
		name       string
		flags, env map[string]string
		want       string
	}{
		{"flag beats env and file", values("flag"), values("env"), "flag"},
		{"env beats file", nil, values("env"), "env"},
		{"file", nil, nil, "file"},
		{"empty values count as unset", emptied, emptied, "file"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := Load(tt.flags, env(tt.env), path)
			if err != nil {
				t.Fatal(err)
			}
			v := values(tt.want)
			want := Config{v[KeyServerURL], v[KeyStateDir], v[KeyDiskPath], v[KeyDockerHost]}
			if got != want {
				t.Errorf("got %+v, want %+v", got, want)
			}
		})
	}
}

func TestLoadFileSyntax(t *testing.T) {
	path := writeFile(t, "# comment\r\n\r\nexport SERVERHELM_URL=\"https://example.test\"\r\n STATE_DIR = '/srv/state' \r\nnot a setting\r\n#DISK_PATH=/nope\r\n")
	got, err := Load(nil, env(nil), path)
	if err != nil {
		t.Fatal(err)
	}
	if got.ServerURL != "https://example.test" || got.StateDir != "/srv/state" || got.DiskPath != "/" {
		t.Errorf("unexpected settings: %+v", got)
	}
}

func TestLoadErrors(t *testing.T) {
	missing := filepath.Join(t.TempDir(), "agent.env")
	tests := []struct {
		name string
		url  string
		file string
		want error
	}{
		{"no url", "", missing, ErrMissingURL},
		{"plain http", "http://example.test", missing, api.ErrInvalidURL},
		{"malformed", "example.test", missing, api.ErrInvalidURL},
		{"unreadable file", "https://example.test", t.TempDir(), ErrUnreadableFile},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := Load(map[string]string{KeyServerURL: tt.url}, env(nil), tt.file)
			if !errors.Is(err, tt.want) {
				t.Errorf("err = %v, want %v", err, tt.want)
			}
		})
	}
}
