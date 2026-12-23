package main

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"testing/fstest"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/sysinfo"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// newApp returns an app that sees only env, and none of the real machine.
func newApp(t *testing.T, stdout, stderr *apitest.Output, env map[string]string) *app {
	t.Helper()
	return &app{
		stdin:  strings.NewReader(""),
		stdout: terminal.Stream{Writer: stdout},
		stderr: terminal.Stream{Writer: stderr},
		lookupEnv: func(key string) (string, bool) {
			v, ok := env[key]
			return v, ok
		},
		configFile: filepath.Join(t.TempDir(), "agent.env"),
		clock:      clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
		host: sysinfo.Host{FS: fstest.MapFS{
			"etc/os-release": {Data: []byte("NAME=\"Ubuntu\"\nVERSION_ID=\"24.04\"\n")},
			"proc/stat":      {Data: []byte("btime 1769817600\n")},
		}},
	}
}

func testContext(t *testing.T) context.Context {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	t.Cleanup(cancel)
	return ctx
}

func TestVersionAndHelp(t *testing.T) {
	for args, want := range map[string]string{
		"version":     "serverhelm-agent dev\n",
		"help":        usageText + "\n",
		"--help":      usageText + "\n",
		"pair --help": usageText + "\n",
	} {
		var stdout, stderr apitest.Output
		code := newApp(t, &stdout, &stderr, nil).run(testContext(t), strings.Fields(args))
		if code != 0 || stdout.String() != want || stderr.String() != "" {
			t.Errorf("%s: code %d, stdout %q, stderr %q", args, code, stdout.String(), stderr.String())
		}
	}
}

func TestWrongUsage(t *testing.T) {
	for _, args := range []string{"", "bogus", "version extra", "run extra", "run --bogus", "run --force", "status --url"} {
		var stdout, stderr apitest.Output
		code := newApp(t, &stdout, &stderr, nil).run(testContext(t), strings.Fields(args))
		if code != 2 || stdout.String() != "" || stderr.String() != usageText+"\n" {
			t.Errorf("%q: code %d, stdout %q, stderr %q", args, code, stdout.String(), stderr.String())
		}
	}
}

func TestSettingsProblems(t *testing.T) {
	unreadable := t.TempDir() // a directory cannot be read as a file
	tests := []struct {
		name, args, file, want string
	}{
		{"missing address", "", "", "✗ SERVERHELM_URL tanımlı değil. /etc/serverhelm/agent.env dosyasını kontrol et.\n"},
		{"plain http", " --url http://example.test", "", "✗ SERVERHELM_URL geçersiz. Adres https:// ile başlamalı; http:// yalnızca localhost için kabul edilir.\n"},
		{"unreadable file", " --url https://example.test", unreadable, "✗ /etc/serverhelm/agent.env okunamadı. Komutu sudo ile çalıştır.\n"},
	}
	for _, tt := range tests {
		for _, command := range []string{"pair", "run", "status"} {
			t.Run(tt.name+"/"+command, func(t *testing.T) {
				var stdout, stderr apitest.Output
				a := newApp(t, &stdout, &stderr, nil)
				if tt.file != "" {
					a.configFile = tt.file
				}
				code := a.run(testContext(t), strings.Fields(command+tt.args))
				if code != 2 || stdout.String() != "" || stderr.String() != tt.want {
					t.Errorf("code %d, stdout %q, stderr %q", code, stdout.String(), stderr.String())
				}
			})
		}
	}
}

func TestStatus(t *testing.T) {
	const token = "shagt_status"
	tests := []struct {
		name            string
		paired, running bool
		code            int
		want            string
	}{
		{"paired and reachable", true, true, 0, "var"},
		{"not paired", false, true, 1, "yok"},
		{"unreachable", true, false, 1, "var"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			backend := apitest.New(t)
			stateDir := t.TempDir()
			if tt.paired {
				if err := tokenstore.New(stateDir).Save(token); err != nil {
					t.Fatal(err)
				}
			}
			if !tt.running {
				backend.Stop()
			}
			var stdout, stderr apitest.Output
			a := newApp(t, &stdout, &stderr, map[string]string{"SERVERHELM_URL": backend.URL(), "STATE_DIR": stateDir})
			if code := a.run(testContext(t), []string{"status"}); code != tt.code {
				t.Errorf("exit code = %d, want %d", code, tt.code)
			}
			want := "Sürüm:               dev\n" +
				"Sunucu adresi:       " + backend.URL() + "\n" +
				"Eşleşme:             " + tt.want + "\n"
			if got := stdout.String(); got != want {
				t.Errorf("stdout:\n%s\nwant:\n%s", got, want)
			}
			wantErr := ""
			if !tt.running {
				wantErr = "✗ Sunucuya ulaşılamadı: " + backend.URL() + "\n"
			}
			if got := stderr.String(); got != wantErr {
				t.Errorf("stderr = %q, want %q", got, wantErr)
			}
			if n := len(backend.Heartbeats); n != 0 {
				t.Errorf("status sent %d heartbeats", n)
			}
		})
	}
}

// agent is a running "serverhelm-agent run" together with everything needed to
// drive it.
type agent struct {
	t       *testing.T
	ctx     context.Context
	backend *apitest.Backend
	clock   *clock.Fake
	env     map[string]string
	logs    apitest.Output // stdout and stderr of run
	pairOut apitest.Output // stdout and stderr of every pair
	stop    context.CancelFunc
	done    chan int
}

func startAgent(t *testing.T, savedToken string) *agent {
	t.Helper()
	backend := apitest.New(t)
	ag := &agent{
		t:       t,
		ctx:     testContext(t),
		backend: backend,
		clock:   clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
		env:     map[string]string{"SERVERHELM_URL": backend.URL(), "STATE_DIR": t.TempDir()},
		done:    make(chan int, 1),
	}
	if savedToken != "" {
		backend.AddToken(savedToken)
		ag.save(savedToken)
	}
	runCtx, stop := context.WithCancel(ag.ctx)
	ag.stop = stop
	a := newApp(t, &ag.logs, &ag.logs, ag.env)
	a.clock = ag.clock
	go func() { ag.done <- a.run(runCtx, []string{"run"}) }()
	return ag
}

func (ag *agent) save(token string) {
	ag.t.Helper()
	if err := tokenstore.New(ag.env["STATE_DIR"]).Save(api.Secret(token)); err != nil {
		ag.t.Fatal(err)
	}
}

// pair runs the real pair command next to the running agent and approves it.
func (ag *agent) pair() {
	ag.t.Helper()
	a := newApp(ag.t, &ag.pairOut, &ag.pairOut, ag.env)
	done := make(chan int, 1)
	go func() { done <- a.run(ag.ctx, []string{"pair", "--force"}) }()
	ag.backend.Answer(ag.backend.NextCode(), "approved")
	if code := <-done; code != 0 {
		ag.t.Fatalf("pair exited with %d:\n%s", code, ag.pairOut.String())
	}
}

// advance waits until n timers are pending and then moves the clock. A running
// session has two timers (heartbeat and token file), a waiting agent has one.
func (ag *agent) advance(n int, d time.Duration) {
	ag.t.Helper()
	if err := ag.clock.BlockUntil(ag.ctx, n); err != nil {
		ag.t.Fatalf("agent did not reach %d pending timers: %v; logs:\n%s", n, err, ag.logs.String())
	}
	ag.clock.Advance(d)
}

func (ag *agent) wantHeartbeat(token string) {
	ag.t.Helper()
	hb := ag.backend.NextHeartbeat()
	if hb.Token != token {
		ag.t.Errorf("heartbeat used another token than expected")
	}
	if hb.Body["version"] != "dev" || hb.Body["os_info"] != "Ubuntu 24.04" || hb.Body["booted_at"] != "2026-01-31T00:00:00Z" {
		ag.t.Errorf("unexpected heartbeat body: %v", hb.Body)
	}
}

// finish stops the agent and checks that no credential was ever written.
func (ag *agent) finish() {
	ag.t.Helper()
	ag.stop()
	if code := <-ag.done; code != 0 {
		ag.t.Errorf("run exited with %d, want 0", code)
	}
	if err := ag.clock.BlockUntil(ag.ctx, 0); err != nil {
		ag.t.Errorf("timers are still pending after the agent stopped: %v", err)
	}
	secrets := ag.backend.Secrets()
	if len(secrets) == 0 {
		ag.t.Error("the test handed out no credentials")
	}
	for _, secret := range secrets {
		if strings.Contains(ag.logs.String()+ag.pairOut.String(), secret) {
			ag.t.Error("a credential was written to the output")
		}
	}
}

func (ag *agent) wantWarnings(n int) {
	ag.t.Helper()
	const warning = `"msg":"Ajan eşleştirilmemiş. Bekleniyor: sudo serverhelm-agent pair"`
	ag.logs.WaitFor(ag.t, warning, n)
	if got := strings.Count(ag.logs.String(), warning); got != n {
		ag.t.Errorf("%d pairing warnings, want %d; logs:\n%s", got, n, ag.logs.String())
	}
}

// The whole life of an agent without restarting the process: not paired →
// paired → heartbeats → revoked → silent → paired again.
func TestPairHeartbeatRevokeRepair(t *testing.T) {
	ag := startAgent(t, "")
	ag.wantWarnings(1)
	for range 50 {
		ag.advance(1, 2*time.Second)
	}
	ag.wantWarnings(1)
	if n := ag.backend.Requests(); n != 0 {
		t.Errorf("an agent without a token sent %d requests", n)
	}

	ag.pair()
	ag.advance(1, 2*time.Second)
	ag.wantHeartbeat("shagt_test-1")
	for range 3 {
		ag.advance(2, 30*time.Second)
		ag.wantHeartbeat("shagt_test-1")
	}

	ag.backend.RevokeAll()
	ag.advance(2, 30*time.Second)
	ag.wantWarnings(2)
	requests := ag.backend.Requests()
	for range 100 {
		ag.advance(1, 2*time.Second)
	}
	if err := ag.clock.BlockUntil(ag.ctx, 1); err != nil {
		t.Fatal(err)
	}
	if n := ag.backend.Requests(); n != requests {
		t.Errorf("a revoked agent sent %d requests", n-requests)
	}
	ag.wantWarnings(2)

	ag.pair()
	ag.advance(1, 2*time.Second)
	ag.wantHeartbeat("shagt_test-2")
	ag.finish()
	ag.wantWarnings(2)
}

func TestReconnectAfterBackendOutage(t *testing.T) {
	const token = "shagt_outage"
	ag := startAgent(t, token)
	ag.wantHeartbeat(token)
	if err := ag.clock.BlockUntil(ag.ctx, 2); err != nil {
		t.Fatal(err)
	}

	ag.backend.Stop()
	for range 5 {
		ag.advance(2, time.Minute)
	}
	if err := ag.clock.BlockUntil(ag.ctx, 2); err != nil {
		t.Fatal(err)
	}
	if n := len(ag.backend.Heartbeats); n != 0 {
		t.Fatalf("%d heartbeats arrived during the outage", n)
	}

	ag.backend.Start()
	ag.advance(2, time.Minute) // the longest possible delay between attempts
	ag.wantHeartbeat(token)
	ag.advance(2, 30*time.Second)
	ag.wantHeartbeat(token)
	ag.finish()

	logs := ag.logs.String()
	for text, want := range map[string]int{
		"connected to backend":     2,
		"backend is not reachable": 1,
		"Ajan eşleştirilmemiş":     0,
	} {
		if got := strings.Count(logs, text); got != want {
			t.Errorf("%q logged %d times, want %d; logs:\n%s", text, got, want, logs)
		}
	}
}

// A backend that starts after the agent is the same case for a new process.
func TestStartWhileBackendIsDown(t *testing.T) {
	const token = "shagt_early"
	ag := startAgent(t, "")
	ag.wantWarnings(1)
	ag.backend.Stop()
	ag.backend.AddToken(token)
	ag.save(token)
	ag.advance(1, 2*time.Second)
	ag.logs.WaitFor(t, "backend is not reachable", 1)

	ag.backend.Start()
	ag.advance(2, 2*time.Second) // the first retry comes after at most 2 s
	ag.wantHeartbeat(token)
	ag.finish()
}

func TestTokenReplacedOrRemovedWhileConnected(t *testing.T) {
	const first, second = "shagt_first", "shagt_second"
	ag := startAgent(t, first)
	ag.wantHeartbeat(first)

	ag.backend.AddToken(second)
	ag.save(second)
	ag.advance(2, 2*time.Second)
	ag.wantHeartbeat(second)
	ag.wantWarnings(0)

	if err := os.Remove(filepath.Join(ag.env["STATE_DIR"], "agent.token")); err != nil {
		t.Fatal(err)
	}
	ag.advance(2, 2*time.Second)
	ag.wantWarnings(1)
	requests := ag.backend.Requests()
	ag.advance(1, time.Minute)
	if err := ag.clock.BlockUntil(ag.ctx, 1); err != nil {
		t.Fatal(err)
	}
	if n := ag.backend.Requests(); n != requests {
		t.Errorf("%d requests without a token", n-requests)
	}
	ag.finish()
}

func TestRunStopsDuringRequest(t *testing.T) {
	ctx, cancel := context.WithCancel(testContext(t))
	server := httptest.NewServer(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		// The server notices a closed connection only after reading the body.
		_, _ = io.Copy(io.Discard, r.Body)
		cancel()
		<-r.Context().Done()
	}))
	defer server.Close()

	stateDir := t.TempDir()
	if err := tokenstore.New(stateDir).Save("shagt_hang"); err != nil {
		t.Fatal(err)
	}
	var logs apitest.Output
	a := newApp(t, &logs, &logs, map[string]string{
		"SERVERHELM_URL": strings.Replace(server.URL, "127.0.0.1", "localhost", 1),
		"STATE_DIR":      stateDir,
	})
	if code := a.run(ctx, []string{"run"}); code != 0 {
		t.Errorf("exit code = %d, want 0", code)
	}
	if got := logs.String(); strings.Contains(got, "WARN") || strings.Contains(got, "ERROR") {
		t.Errorf("a normal stop was reported as a problem:\n%s", got)
	}
}
