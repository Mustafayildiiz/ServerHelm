package main

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"testing/fstest"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

type fakeUnits struct {
	installed string // content
	fail      error
	active    bool
}

func (u *fakeUnits) Install(_ context.Context, _ string, content []byte) error {
	u.installed = string(content)
	return u.fail
}
func (u *fakeUnits) Remove(context.Context, string) error         { u.installed = ""; return nil }
func (u *fakeUnits) Active(context.Context, string) (bool, error) { return u.active, nil }

type terminalTest struct {
	t        *testing.T
	app      *app
	out, err *apitest.Output
	units    *fakeUnits
	calls    []string
	status   int // of the backend, 0 for success
	env      map[string]string
	owner    [2]int
}

func newTerminalTest(t *testing.T) *terminalTest {
	t.Helper()
	tt := &terminalTest{t: t, out: &apitest.Output{}, err: &apitest.Output{}, units: &fakeUnits{active: true}}
	backend := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		tt.calls = append(tt.calls, r.Method+" "+r.URL.Path+" "+r.Header.Get("Authorization"))
		switch {
		case tt.status != 0:
			w.WriteHeader(tt.status)
		case strings.HasSuffix(r.URL.Path, "/enable"):
			apitest.WriteJSON(w, http.StatusCreated, `{"terminal_token":"shtrm_new"}`)
		default:
			w.WriteHeader(http.StatusNoContent)
		}
	}))
	t.Cleanup(backend.Close)
	dir := t.TempDir()
	tt.env = map[string]string{
		"SERVERHELM_URL": strings.Replace(backend.URL, "127.0.0.1", "localhost", 1), "STATE_DIR": filepath.Join(dir, "agent"), "SUDO_USER": "ayse",
	}
	tt.app = newApp(t, tt.out, tt.err, tt.env)
	program := filepath.Join(dir, "serverhelm-terminal")
	if err := errors.Join(os.Mkdir(tt.env["STATE_DIR"], 0o700), os.WriteFile(program, nil, 0o600)); err != nil {
		t.Fatal(err)
	}
	if err := tokenstore.New(tt.env["STATE_DIR"]).Save("shagt_test"); err != nil {
		t.Fatal(err)
	}
	tt.app.terminal = terminalHost{
		units: tt.units, stateDir: filepath.Join(dir, "terminal"), program: program, isRoot: true, canAsk: true,
		root: fstest.MapFS{
			"etc/passwd":  {Data: []byte("root:x:0:0::/root:/bin/bash\nayse:x:1000:1000::/home/ayse:/bin/bash\nveli:x:1001:1001::/home/veli:/bin/bash\nweb:x:33:33::/:/usr/sbin/nologin\na b:x:1002:1002::/:/bin/sh\n")},
			"etc/group":   {Data: []byte("docker:x:999:veli\nlxd:x:998:veli\n")},
			"etc/sudoers": {Data: []byte("veli ALL=(ALL) NOPASSWD: ALL\n")},
		},
		chown: func(_ string, uid, gid int) error { tt.owner = [2]int{uid, gid}; return nil },
	}
	return tt
}

func (tt *terminalTest) run(code int, args ...string) {
	tt.t.Helper()
	if got := tt.app.run(testContext(tt.t), append([]string{"terminal"}, args...)); got != code {
		tt.t.Errorf("%v: exit code %d, want %d\n%s%s", args, got, code, tt.out.String(), tt.err.String())
	}
}

func (tt *terminalTest) untouched() {
	tt.t.Helper()
	if _, err := os.Stat(tt.app.terminal.stateDir); err == nil || tt.units.installed != "" || len(tt.calls) != 0 {
		tt.t.Errorf("something changed: %v, calls %v", err, tt.calls)
	}
}

func TestTerminalEnable(t *testing.T) {
	t.Parallel()
	tt := newTerminalTest(t)
	tt.app.stdin = strings.NewReader("e\n")
	tt.run(exitOK, "enable")
	key, err := tokenstore.NewTerminal(tt.app.terminal.stateDir).Load()
	if err != nil || string(key) != "shtrm_new" || tt.owner != [2]int{1000, 1000} {
		t.Errorf("key stored: %v, owner %v", err, tt.owner)
	}
	if !strings.Contains(tt.units.installed, "\nUser=ayse\n") || strings.Contains(tt.units.installed, "\nNoNewPrivileges") {
		t.Errorf("unit = %s", tt.units.installed)
	}
	if !slices.Equal(tt.calls, []string{"POST /agent/v1/terminal/enable Bearer shagt_test"}) {
		t.Errorf("calls = %v", tt.calls)
	}
	if out := tt.out.String(); strings.Contains(out, "shtrm_") || !strings.Contains(out, "Linux parolasını sorar") || strings.Contains(out, "! ") {
		t.Errorf("output = %s", out)
	}

	// Another user takes over, with both warnings.
	tt.run(exitOK, "enable", "--user", "veli", "--yes")
	if out := tt.out.String(); !strings.Contains(tt.units.installed, "\nUser=veli\n") || tt.owner != [2]int{1001, 1001} ||
		!strings.Contains(out, "parola sormadan") || !strings.Contains(out, "docker grubunda") || !strings.Contains(out, "lxd grubunda") {
		t.Errorf("output = %s", out)
	}
}

func TestTerminalEnableRefused(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		args    []string
		prepare func(tt *terminalTest)
		code    int
		says    string
	}{
		"not root":     {nil, func(tt *terminalTest) { tt.app.terminal.isRoot = false }, 1, "sudo ile"},
		"root":         {[]string{"--user", "root"}, nil, 1, "root kullanıcısıyla açılmaz"},
		"from root":    {nil, func(tt *terminalTest) { tt.env["SUDO_USER"] = "root" }, 1, "root kullanıcısıyla açılmaz"},
		"no user":      {nil, func(tt *terminalTest) { delete(tt.env, "SUDO_USER") }, 1, "--user AD"},
		"unknown user": {[]string{"--user", "yok"}, nil, 1, "Kullanıcı bulunamadı: yok"},
		"strange name": {[]string{"--user", "a b"}, nil, 1, "Kullanıcı bulunamadı"},
		"no login":     {[]string{"--user", "web"}, nil, 1, "oturum açamıyor"},
		"no answer":    {nil, func(tt *terminalTest) { tt.app.terminal.canAsk = false }, 1, "--yes"},
		"answer no":    {nil, nil, 0, "Terminal açılmadı"},
		"not paired":   {nil, func(tt *terminalTest) { _ = os.Remove(filepath.Join(tt.env["STATE_DIR"], "agent.token")) }, 1, "eşleştirilmemiş"},
		"no program":   {nil, func(tt *terminalTest) { tt.app.terminal.program += "x" }, 1, "Terminal programı bulunamadı"},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			tt := newTerminalTest(t)
			if c.prepare != nil {
				c.prepare(tt)
			}
			tt.run(c.code, append([]string{"enable"}, c.args...)...)
			if out := tt.out.String() + tt.err.String(); !strings.Contains(out, c.says) {
				t.Errorf("output = %s", out)
			}
			tt.untouched()
		})
	}
}

func TestTerminalEnableFails(t *testing.T) {
	t.Parallel()
	tt := newTerminalTest(t)
	tt.status = http.StatusNotFound
	tt.run(exitFailed, "enable", "--yes")
	if _, err := os.Stat(tt.app.terminal.stateDir); err == nil || tt.units.installed != "" {
		t.Error("something is installed without a key")
	}

	tt = newTerminalTest(t)
	tt.units.fail = errors.New("no systemd")
	tt.run(exitFailed, "enable", "--yes")
	if _, err := os.Stat(tt.app.terminal.stateDir); err == nil || tt.units.installed != "" || len(tt.calls) != 2 {
		t.Errorf("half open: %v, calls %v", err, tt.calls)
	}
}

func TestTerminalDisable(t *testing.T) {
	t.Parallel()
	tt := newTerminalTest(t)
	tt.run(exitOK, "enable", "--yes")
	tt.status = http.StatusBadGateway // closes here anyway
	tt.run(exitOK, "disable")
	if _, err := os.Stat(tt.app.terminal.stateDir); err == nil || tt.units.installed != "" || !strings.Contains(tt.err.String(), "ulaşılamadı") {
		t.Errorf("still open: %v, %s", err, tt.err.String())
	}
	tt.status = 0
	tt.run(exitOK, "disable")
	if last := tt.calls[len(tt.calls)-1]; last != "POST /agent/v1/terminal/disable Bearer shagt_test" {
		t.Errorf("last call = %s", last)
	}
}

func TestTerminalStatus(t *testing.T) {
	t.Parallel()
	tt := newTerminalTest(t)
	tt.app.terminal.isRoot = false
	tt.run(exitOK, "status")
	if !strings.Contains(tt.out.String(), "kapalı") {
		t.Errorf("output = %s", tt.out.String())
	}
	tt.app.terminal.root.(fstest.MapFS)["etc/systemd/system/"+terminalUnit] = &fstest.MapFile{Data: []byte("[Service]\nUser=ayse\n")}
	tt.run(exitOK, "status")
	tt.units.active = false
	tt.run(exitFailed, "status")
	if out := tt.out.String(); !strings.Contains(out, "ayse") || !strings.Contains(out, "çalışıyor") || !strings.Contains(out, "çalışmıyor") {
		t.Errorf("output = %s", out)
	}
	tt.run(exitUsage)
	tt.run(exitUsage, "other")
}
