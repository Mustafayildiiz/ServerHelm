package main

import (
	"context"
	"io"
	"maps"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"
	"testing/fstest"
	"time"

	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/api/types/events"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/dockertest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/metrics"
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
			"etc/os-release":                       {Data: []byte("NAME=\"Ubuntu\"\nVERSION_ID=\"24.04\"\n")},
			"proc/stat":                            {Data: []byte("btime 1769817600\n")},
			"run/reboot-required":                  {},
			"sys/class/power_supply/BAT1/type":     {Data: []byte("Battery\n")},
			"sys/class/power_supply/BAT1/status":   {Data: []byte("Discharging\n")},
			"sys/class/power_supply/BAT1/capacity": {Data: []byte("64\n")},
		}},
		docker:  func(string) docker.Engine { return dockertest.New(t) },
		metrics: func(diskPath string) metrics.Source { return &machine{diskPath: diskPath} },
	}
}

// machine is an idle server whose disk is full unless DISK_PATH is the default.
type machine struct {
	diskPath string
	uptime   float64
}

func (m *machine) Read(context.Context) (metrics.Reading, error) {
	m.uptime++
	r := metrics.Reading{CPU: metrics.CPUTime{Total: m.uptime}, Network: map[string]metrics.Traffic{}}
	if m.diskPath != "/" {
		r.DiskPct = 100
		r.Disk = &metrics.Amount{Used: 7, Total: 7}
	}
	return r, nil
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
		name                    string
		paired, running, docker bool
		code                    int
		want                    string
	}{
		{"paired and reachable", true, true, true, 0, "var"},
		{"not paired", false, true, true, 1, "yok"},
		{"unreachable", true, false, true, 1, "var"},
		{"without Docker", true, true, false, 0, "var"},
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
			a := newApp(t, &stdout, &stderr, map[string]string{
				"SERVERHELM_URL": backend.URL(), "STATE_DIR": stateDir, "DOCKER_HOST": "tcp://docker.test:2375",
			})
			engine := dockertest.New(t,
				dockertest.Container{Name: "web", Labels: dockertest.Labels, State: container.StateRunning},
				dockertest.Container{Name: "db", Labels: dockertest.Labels, State: container.StateExited},
				dockertest.Container{Name: "private", State: container.StateRunning},
			)
			dockerLines := "Docker:              erişilebilir\nGörünen konteyner:   2\n"
			if !tt.docker {
				engine.Stop()
				dockerLines = "Docker:              ulaşılamıyor\nGörünen konteyner:   -\n"
			}
			a.docker = func(host string) docker.Engine {
				if host != "tcp://docker.test:2375" {
					t.Errorf("Docker host = %q", host)
				}
				return engine
			}
			if code := a.run(testContext(t), []string{"status"}); code != tt.code {
				t.Errorf("exit code = %d, want %d", code, tt.code)
			}
			want := "Sürüm:               dev\n" +
				"Sunucu adresi:       " + backend.URL() + "\n" +
				"Eşleşme:             " + tt.want + "\n" +
				dockerLines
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
			if n := len(backend.Heartbeats) + len(backend.Services); n != 0 {
				t.Errorf("status sent %d heartbeats or service lists", n)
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
	docker  *dockertest.Engine
	clock   *clock.Fake
	env     map[string]string
	logs    apitest.Output // stdout and stderr of run
	pairOut apitest.Output // stdout and stderr of every pair
	stop    context.CancelFunc
	done    chan int
}

func startAgent(t *testing.T, savedToken string, containers ...dockertest.Container) *agent {
	t.Helper()
	backend := apitest.New(t)
	ag := &agent{
		t:       t,
		ctx:     testContext(t),
		backend: backend,
		docker:  dockertest.New(t, containers...),
		clock:   clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
		env:     map[string]string{"SERVERHELM_URL": backend.URL(), "STATE_DIR": t.TempDir(), "DISK_PATH": "/srv"},
		done:    make(chan int, 1),
	}
	backend.SetClock(ag.clock.Now)
	if savedToken != "" {
		backend.AddToken(savedToken)
		ag.save(savedToken)
	}
	runCtx, stop := context.WithCancel(ag.ctx)
	ag.stop = stop
	a := newApp(t, &ag.logs, &ag.logs, ag.env)
	a.clock = ag.clock
	a.docker = func(string) docker.Engine { return ag.docker }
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

// Pending timers of an agent that has nothing to do right now.
const (
	unpaired     = 1 // token file
	connected    = 4 // token file, heartbeat, service list and metrics; the request for commands is held open
	collecting   = 5 // the same while events are collected for the next list
	disconnected = 5 // backend outage: also the next request for commands
)

// advance waits until n timers are pending and then moves the clock.
func (ag *agent) advance(n int, d time.Duration) {
	ag.t.Helper()
	if err := ag.clock.BlockUntil(ag.ctx, n); err != nil {
		ag.t.Fatalf("agent did not reach %d pending timers: %v; logs:\n%s", n, err, ag.logs.String())
	}
	ag.clock.Advance(d)
}

// refuseTogether lets the backend answer the next heartbeat only after the
// sample of the same moment has arrived. The answer to a revoked agent cancels
// the other request, which could be counted at any later time otherwise.
func (ag *agent) refuseTogether() {
	arrived := make(chan struct{})
	ag.backend.Fail("/metrics", func(_ http.ResponseWriter, r *http.Request, _ http.Handler) {
		// The server notices a closed connection only after reading the body.
		_, _ = io.Copy(io.Discard, r.Body)
		close(arrived)
		<-r.Context().Done()
	})
	ag.backend.Fail("/heartbeat", func(w http.ResponseWriter, r *http.Request, next http.Handler) {
		select {
		case <-arrived:
		case <-ag.ctx.Done():
		}
		next.ServeHTTP(w, r)
	})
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
	power := map[string]any{"on_battery": true, "battery_pct": 64.0, "battery_health_pct": nil}
	if s, _ := hb.Body["system"].(map[string]any); s["reboot_required"] != true || !reflect.DeepEqual(s["power"], power) {
		ag.t.Errorf("unexpected system: %v", s)
	}
}

// Ping and amounts are measured besides the heartbeat, so the next one has them.
func TestHeartbeatTakesFinishedMeasurements(t *testing.T) {
	ag := startAgent(t, "shagt_test-1")
	ag.backend.NextHeartbeat()
	for range 5 {
		ag.advance(connected, 30*time.Second)
		s, _ := ag.backend.NextHeartbeat().Body["system"].(map[string]any)
		if s["ping_ms"] == 1.0 && s["disk_used_bytes"] == 7.0 && s["disk_total_bytes"] == 7.0 {
			ag.finish()
			return
		}
	}
	t.Error("no heartbeat had the ping and the amounts")
	ag.finish()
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
	if strings.Contains(ag.logs.String(), dockertest.SecretEnv) {
		ag.t.Error("the environment of a container was written to the output")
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
		ag.advance(unpaired, 2*time.Second)
	}
	ag.wantWarnings(1)
	if n := ag.backend.Requests(); n != 0 {
		t.Errorf("an agent without a token sent %d requests", n)
	}

	ag.pair()
	ag.advance(unpaired, 2*time.Second)
	ag.wantHeartbeat("shagt_test-1")
	for range 2 {
		ag.advance(connected, 30*time.Second)
		ag.wantHeartbeat("shagt_test-1")
	}

	// The service list is sent every 60 seconds. A list that is on its way when
	// the token is revoked is canceled, and the backend could count it late. So
	// wait for the last one; the next requests are a heartbeat and a sample.
	ag.backend.WaitUntilIdle()
	if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
		t.Fatal(err)
	}
	ag.backend.RevokeAll()
	ag.refuseTogether()
	ag.advance(connected, 30*time.Second)
	ag.wantWarnings(2)
	requests := ag.backend.Requests()
	for range 100 {
		ag.advance(unpaired, 2*time.Second)
	}
	if err := ag.clock.BlockUntil(ag.ctx, unpaired); err != nil {
		t.Fatal(err)
	}
	if n := ag.backend.Requests(); n != requests {
		t.Errorf("a revoked agent sent %d requests", n-requests)
	}
	ag.wantWarnings(2)

	ag.pair()
	ag.advance(unpaired, 2*time.Second)
	ag.wantHeartbeat("shagt_test-2")
	ag.finish()
	ag.wantWarnings(2)
}

func TestReconnectAfterBackendOutage(t *testing.T) {
	const token = "shagt_outage"
	ag := startAgent(t, token)
	ag.wantHeartbeat(token)
	if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
		t.Fatal(err)
	}

	ag.backend.Stop()
	for range 5 {
		ag.advance(disconnected, time.Minute)
	}
	if err := ag.clock.BlockUntil(ag.ctx, disconnected); err != nil {
		t.Fatal(err)
	}
	if n := len(ag.backend.Heartbeats); n != 0 {
		t.Fatalf("%d heartbeats arrived during the outage", n)
	}

	ag.backend.Start()
	ag.advance(disconnected, time.Minute) // the longest possible delay between attempts
	ag.wantHeartbeat(token)
	ag.advance(connected, 30*time.Second)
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
	ag.advance(unpaired, 2*time.Second)
	ag.logs.WaitFor(t, "backend is not reachable", 1)

	ag.backend.Start()
	ag.advance(connected, 2*time.Second) // the first retry comes after at most 2 s
	ag.wantHeartbeat(token)
	ag.finish()
}

func TestTokenReplacedOrRemovedWhileConnected(t *testing.T) {
	const first, second = "shagt_first", "shagt_second"
	ag := startAgent(t, first)
	ag.wantHeartbeat(first)
	const each = 3 // requests of a new session: heartbeat, service list, commands
	ag.backend.WaitForRequests(each)

	ag.backend.AddToken(second)
	ag.save(second)
	ag.advance(connected, 2*time.Second)
	ag.wantHeartbeat(second)
	ag.backend.WaitForRequests(2 * each)
	ag.wantWarnings(0)

	if err := os.Remove(filepath.Join(ag.env["STATE_DIR"], "agent.token")); err != nil {
		t.Fatal(err)
	}
	ag.advance(connected, 2*time.Second)
	ag.wantWarnings(1)
	requests := ag.backend.Requests()
	ag.advance(unpaired, time.Minute)
	if err := ag.clock.BlockUntil(ag.ctx, unpaired); err != nil {
		t.Fatal(err)
	}
	if n := ag.backend.Requests(); n != requests {
		t.Errorf("%d requests without a token", n-requests)
	}
	ag.finish()
}

// Package metrics tests the details; this is the way through the run command.
func TestMetricsThroughRun(t *testing.T) {
	const token = "shagt_samples"
	ag := startAgent(t, token)
	ag.advance(connected, 30*time.Second)
	want := map[string]any{
		"ts": "2026-01-31T14:32:30Z", "cpu_pct": 0.0, "mem_pct": 0.0, "disk_pct": 100.0,
		"temp_c": nil, "net_rx_bps": 0.0, "net_tx_bps": 0.0,
	}
	if got := ag.backend.NextMetrics(); len(got) != 1 || !maps.Equal(got[0].(map[string]any), want) {
		t.Errorf("samples = %v, want %v", got, want)
	}

	// The next pairing can be for another server, which must not get the samples
	// that are still waiting.
	const other = "shagt_other"
	for range 5 {
		ag.backend.Fail("/metrics", func(w http.ResponseWriter, r *http.Request, next http.Handler) {
			if strings.HasSuffix(r.Header.Get("Authorization"), other) {
				next.ServeHTTP(w, r)
				return
			}
			apitest.Unavailable(w, r, next)
		})
	}
	ag.advance(connected, 30*time.Second)
	ag.logs.WaitFor(t, "metrics were not delivered", 1)
	if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
		t.Fatal(err)
	}
	ag.backend.AddToken(other)
	ag.save(other)
	ag.advance(connected, 2*time.Second)
	for ag.backend.NextHeartbeat().Token != other {
		continue // from the time before
	}
	ag.advance(connected, 30*time.Second)
	if samples := ag.backend.NextMetrics(); len(samples) != 1 || samples[0].(map[string]any)["ts"] != "2026-01-31T14:33:32Z" {
		t.Errorf("the new session sent %v, want only its own sample", samples)
	}
	ag.finish()
}

// Package docker tests the details; this is the way from the Docker socket to
// the backend through the run command.
func TestServicesFollowDocker(t *testing.T) {
	const token = "shagt_services"
	web := dockertest.Container{Name: "web", Labels: dockertest.Labels, State: container.StateRunning}
	private := dockertest.Container{Name: "private", State: container.StateRunning}
	ag := startAgent(t, token, web, private)
	wantWeb := func(status string) {
		t.Helper()
		services := ag.backend.NextServices()
		if len(services) != 1 {
			t.Fatalf("services = %v, want only the labeled one", services)
		}
		if got := services[0].(map[string]any); got["external_ref"] != "web" || got["status"] != status {
			t.Errorf("service = %v, want web to be %s", got, status)
		}
	}
	wantWeb("running")

	web.State = container.StateExited
	if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
		t.Fatal(err)
	}
	ag.docker.Set(web)
	ag.docker.Emit(events.ActionDie)
	ag.advance(collecting, time.Second)
	wantWeb("stopped")

	// Without Docker the heartbeats go on and no list is sent.
	if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
		t.Fatal(err)
	}
	ag.docker.Stop()
	ag.logs.WaitFor(t, "docker is not reachable", 1)
	for len(ag.backend.Heartbeats) > 0 {
		<-ag.backend.Heartbeats
	}
	for range 5 {
		ag.advance(connected, time.Minute)
		ag.wantHeartbeat(token)
	}
	if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
		t.Fatal(err)
	}
	if n := len(ag.backend.Services); n != 0 {
		t.Errorf("%d service lists were sent without Docker", n)
	}

	web.State = container.StateRunning
	ag.docker.Set(web)
	ag.docker.Start()
	ag.advance(connected, time.Minute)
	wantWeb("running")
	ag.finish()
	if strings.Contains(ag.logs.String(), "private") {
		t.Errorf("an unlabeled container was logged:\n%s", ag.logs.String())
	}
}

// Package command tests the details; this is the way from the queue of the
// backend to Docker and back, on a machine with a wrong clock.
func TestCommandsThroughRun(t *testing.T) {
	const token = "shagt_commands"
	web := dockertest.Container{
		Name: "web", Labels: dockertest.Labels, State: container.StateRunning,
		Logs: []dockertest.Output{{Text: "output-secret\n"}},
	}
	ag := startAgent(t, token, web, dockertest.Container{Name: "private", State: container.StateRunning})
	serverNow := func() time.Time { return ag.clock.Now().Add(-3 * time.Hour) }
	ag.backend.SetClock(serverNow)
	ag.advance(connected, 30*time.Second) // the heartbeat that reports the time
	ag.wantHeartbeat(token)
	ag.wantHeartbeat(token)
	if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
		t.Fatal(err)
	}
	ag.backend.NextServices()

	command := func(id, action, ref string) apitest.Command {
		return apitest.Command{ID: id, Action: action, Ref: ref, ExpiresAt: serverNow().Add(5 * time.Minute)}
	}
	wantResult := func(id, field, want string) {
		t.Helper()
		if r := ag.backend.NextResult(); r.ID != id || r.Token != token || r.Body[field] != want {
			t.Errorf("result = %v, want %s %s", r, id, want)
		}
	}
	stop := command("1", "stop", "web")
	ag.backend.Queue(stop)
	wantResult("1", "outcome", "succeeded")
	// Docker reports the change itself, which leads to a new list.
	ag.advance(collecting, time.Second)
	if services := ag.backend.NextServices(); services[0].(map[string]any)["status"] != "stopped" {
		t.Errorf("services = %v", services)
	}
	expired := command("4", "start", "web")
	expired.ExpiresAt = serverNow()
	ag.backend.Queue(command("2", "logs_tail", "web"), command("3", "stop", "private"), expired)
	wantResult("2", "output", "output-secret\n")
	wantResult("3", "message", "Konteyner artık ServerHelm'de paylaşılmıyor")
	wantResult("4", "message", "Komutun süresi geçmiş")

	// The process remembers its commands when it is paired again.
	ag.backend.WaitUntilIdle()
	ag.backend.RevokeAll()
	ag.advance(connected, 30*time.Second)
	ag.wantWarnings(1)
	ag.backend.WaitUntilGone()
	ag.pair()
	ag.advance(unpaired, 2*time.Second)
	ag.backend.WaitUntilIdle()
	ag.backend.Queue(stop)
	ag.logs.WaitFor(t, "command was delivered again", 1)
	ag.finish()

	var executed []string
	for _, call := range ag.docker.Calls() {
		if call != "list" && !strings.HasPrefix(call, "inspect ") {
			executed = append(executed, call)
		}
	}
	if want := []string{"stop web 10s", "logs web 200"}; !slices.Equal(executed, want) {
		t.Errorf("executed %q, want %q", executed, want)
	}
	for _, text := range []string{"output-secret", "private"} {
		if strings.Contains(ag.logs.String(), text) {
			t.Errorf("%q was logged:\n%s", text, ag.logs.String())
		}
	}
}

// systemd stops the agent with SIGTERM, for example for an update. A command
// that is being executed is finished and reported first.
func TestStopAndRevokeDuringACommand(t *testing.T) {
	const token = "shagt_busy"
	begin := func(t *testing.T) (ag *agent, release chan struct{}) {
		ag = startAgent(t, token, dockertest.Container{Name: "web", Labels: dockertest.Labels, State: container.StateRunning})
		begun, release := make(chan struct{}), make(chan struct{})
		ag.docker.OnCall(func(ctx context.Context, call string) error {
			if call == "restart web 10s" {
				close(begun)
				<-release
			}
			return ctx.Err()
		})
		ag.backend.Queue(apitest.Command{ID: "1", Action: "restart", Ref: "web", ExpiresAt: ag.clock.Now().Add(time.Hour)})
		<-begun
		return ag, release
	}
	wantRestart := func(t *testing.T, ag *agent) {
		t.Helper()
		calls := ag.docker.Calls()
		if n := len(slices.DeleteFunc(calls, func(call string) bool { return call != "restart web 10s" })); n != 1 {
			t.Errorf("%d restarts", n)
		}
	}

	t.Run("stop", func(t *testing.T) {
		ag, release := begin(t)
		ag.stop()
		// Everything else has ended; only the command is left.
		if err := ag.clock.BlockUntil(ag.ctx, 0); err != nil {
			t.Fatal(err)
		}
		select {
		case <-ag.done:
			t.Fatal("the agent did not wait for the command")
		default:
		}
		close(release)
		if r := ag.backend.NextResult(); r.ID != "1" || r.Body["outcome"] != "succeeded" {
			t.Errorf("result = %v", r)
		}
		ag.finish()
		wantRestart(t, ag)
	})

	t.Run("revoke", func(t *testing.T) {
		ag, release := begin(t)
		// Otherwise the service list could be the request that is refused.
		if err := ag.clock.BlockUntil(ag.ctx, connected); err != nil {
			t.Fatal(err)
		}
		ag.backend.RevokeAll()
		ag.refuseTogether()
		ag.advance(connected, 30*time.Second)
		if err := ag.clock.BlockUntil(ag.ctx, 0); err != nil {
			t.Fatal(err)
		}
		requests := ag.backend.Requests()
		close(release)
		ag.wantWarnings(1)
		if n := ag.backend.Requests(); n != requests {
			t.Errorf("%d requests with a revoked token", n-requests)
		}
		ag.finish()
		wantRestart(t, ag)
	})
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
