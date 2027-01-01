package main

import (
	"context"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// Pending timers of a simulator that has nothing to do right now.
const (
	connected = 4 // token file, heartbeat, service list and metrics
	executing = 5 // the same while a service is being started or stopped
)

// simulator is a running simulator in front of a fake backend. Nothing in these
// tests needs Docker.
type simulator struct {
	t        *testing.T
	ctx      context.Context
	backend  *apitest.Backend
	clock    *clock.Fake
	stateDir string
	output   apitest.Output // stdout and stderr
	console  *io.PipeWriter
	stop     context.CancelFunc
	done     chan int
}

// newSimulator does not start it yet.
func newSimulator(t *testing.T) *simulator {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	t.Cleanup(cancel)
	s := &simulator{
		t:        t,
		ctx:      ctx,
		backend:  apitest.New(t),
		clock:    clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
		stateDir: t.TempDir(),
	}
	s.backend.SetClock(s.clock.Now)
	return s
}

func (s *simulator) start(args ...string) {
	ctx, stop := context.WithCancel(s.ctx)
	stdin, console := io.Pipe()
	s.stop, s.console, s.done = stop, console, make(chan int, 1)
	s.t.Cleanup(func() { _ = console.Close() })
	a := &app{
		stdin:    stdin,
		stdout:   terminal.Stream{Writer: &s.output},
		stderr:   terminal.Stream{Writer: &s.output},
		clock:    s.clock,
		stateDir: s.stateDir,
	}
	args = append([]string{"--url", s.backend.URL()}, args...)
	go func() { s.done <- a.run(ctx, args) }()
}

// startPaired starts with a token of an earlier run and waits until everything
// was sent once.
func startPaired(t *testing.T, args ...string) *simulator {
	t.Helper()
	const token = "shagt_earlier"
	s := newSimulator(t)
	s.backend.AddToken(token)
	dir := filepath.Join(s.stateDir, "agent-sim")
	if err := os.Mkdir(dir, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := tokenstore.New(dir).Save(token); err != nil {
		t.Fatal(err)
	}
	s.start(args...)
	s.backend.WaitUntilIdle()
	s.wantStatus("minecraft", "running")
	return s
}

// block waits until n timers are pending.
func (s *simulator) block(n int) {
	s.t.Helper()
	if err := s.clock.BlockUntil(s.ctx, n); err != nil {
		s.t.Fatalf("the simulator did not reach %d pending timers: %v; output:\n%s", n, err, s.output.String())
	}
}

func (s *simulator) advance(n int, d time.Duration) {
	s.t.Helper()
	s.block(n)
	s.clock.Advance(d)
}

func (s *simulator) queue(id, action, ref string) {
	s.backend.Queue(apitest.Command{ID: id, Action: action, Ref: ref, Lines: 3, ExpiresAt: s.clock.Now().Add(5 * time.Minute)})
}

func (s *simulator) wantResult(id, outcome string) map[string]any {
	s.t.Helper()
	r := s.backend.NextResult()
	if r.ID != id || r.Body["outcome"] != outcome {
		s.t.Errorf("result = %v, want %s %s", r, id, outcome)
	}
	return r.Body
}

// wantStatus checks one service of the next list.
func (s *simulator) wantStatus(ref, status string) {
	s.t.Helper()
	services := s.backend.NextServices()
	for _, v := range services {
		if service := v.(map[string]any); service["external_ref"] == ref {
			if service["status"] != status {
				s.t.Errorf("%s is %v, want %s", ref, service["status"], status)
			}
			return
		}
	}
	s.t.Errorf("%s is not in the list %v", ref, services)
}

// finish stops the simulator and checks that no credential was written.
func (s *simulator) finish() {
	s.t.Helper()
	s.stop()
	s.wantExit(0)
	for _, secret := range s.backend.Secrets() {
		if strings.Contains(s.output.String(), secret) {
			s.t.Error("a credential was written to the output")
		}
	}
}

func (s *simulator) wantExit(want int) {
	s.t.Helper()
	select {
	case code := <-s.done:
		if code != want {
			s.t.Errorf("exit code = %d, want %d; output:\n%s", code, want, s.output.String())
		}
	case <-s.ctx.Done():
		s.t.Fatalf("the simulator did not exit; output:\n%s", s.output.String())
	}
}

// The whole round: pairing → list → command → result → new list, and the same
// again after the token was revoked.
func TestPairCommandResult(t *testing.T) {
	s := newSimulator(t)
	s.start()
	s.output.WaitFor(t, "Bekleniyor...", 1)
	code := s.backend.NextCode()
	s.backend.Answer(code, "approved")
	s.output.WaitFor(t, "✓ Eşleştirildi: "+apitest.ServerName, 1)
	if !strings.Contains(s.output.String(), code) {
		t.Errorf("the code %s is not shown", code)
	}

	heartbeat := s.backend.NextHeartbeat()
	if b := heartbeat.Body; b["version"] != "sim" || b["os_info"] != osInfo || b["booted_at"] != "2026-01-31T14:32:00Z" {
		t.Errorf("heartbeat = %v", b)
	}
	if system, _ := heartbeat.Body["system"].(map[string]any); system["power"] != nil || system["ping_ms"] == nil || system["mem_used_bytes"] == nil {
		t.Errorf("system = %v", system)
	}
	if power := system(s.clock.Now(), 64).Power; power == nil || !power.OnBattery || power.BatteryPct != 64 {
		t.Errorf("--battery 64: power = %+v", power)
	}
	// The sample data of docs/12-kurulum-ve-yayin.md.
	want := []map[string]any{
		{"external_ref": "minecraft", "name": "minecraft", "kind": "game_server", "image": "itzg/minecraft-server", "mem_limit_bytes": 2147483648.0, "status": "running"},
		{"external_ref": "jellyfin", "name": "jellyfin", "kind": "container", "image": "jellyfin/jellyfin", "mem_limit_bytes": nil, "status": "running"},
		{"external_ref": "nextcloud", "name": "nextcloud", "kind": "container", "image": "nextcloud", "mem_limit_bytes": 1073741824.0, "status": "stopped"},
	}
	services := s.backend.NextServices()
	if len(services) != len(want) {
		t.Fatalf("services = %v", services)
	}
	for i, service := range services {
		for field, value := range want[i] {
			if got := service.(map[string]any)[field]; got != value {
				t.Errorf("%s of %s = %v, want %v", field, want[i]["name"], got, value)
			}
		}
	}

	s.backend.WaitUntilIdle()
	s.block(connected)
	s.queue("1", "stop", "minecraft")
	s.advance(executing, operationTime)
	s.wantResult("1", "succeeded")
	s.advance(executing, time.Second) // changes are collected for a second
	s.wantStatus("minecraft", "stopped")

	s.block(connected)
	s.queue("2", "start", "minecraft")
	s.advance(executing, operationTime)
	s.wantResult("2", "succeeded")
	s.advance(executing, time.Second)
	s.wantStatus("minecraft", "running")

	// Like with Docker, a list in the middle of a restart shows it as stopped.
	s.block(connected)
	s.queue("3", "restart", "jellyfin")
	s.advance(executing, operationTime)
	s.advance(executing+1, time.Second)
	s.wantStatus("jellyfin", "stopped")
	s.advance(executing, time.Second)
	s.wantResult("3", "succeeded")
	s.advance(executing, time.Second)
	s.wantStatus("jellyfin", "running")

	// Nothing to do, so it does not take any time.
	s.block(connected)
	s.queue("4", "start", "jellyfin")
	s.wantResult("4", "succeeded")
	s.queue("5", "logs_tail", "jellyfin")
	output, _ := s.wantResult("5", "succeeded")["output"].(string)
	if n := strings.Count(output, "\n"); n != 3 || !strings.HasPrefix(output, "2026-01-31T14:3") {
		t.Errorf("output = %q, want the 3 lines that were asked for", output)
	}
	s.queue("6", "stop", "unknown")
	if message := s.wantResult("6", "rejected")["message"]; message != "Konteyner bulunamadı" {
		t.Errorf("message = %v", message)
	}

	s.backend.WaitUntilIdle()
	s.block(connected)
	s.backend.RevokeAll()
	s.advance(connected, time.Minute)
	s.output.WaitFor(t, "Yeniden eşleştirme gerekiyor", 1)
	s.backend.WaitUntilGone()
	s.backend.Answer(s.backend.NextCode(), "approved")
	s.output.WaitFor(t, "✓ Eşleştirildi", 2)
	s.backend.WaitUntilIdle()
	s.queue("1", "stop", "minecraft")
	s.output.WaitFor(t, "command was delivered again", 1)
	s.finish()
	if strings.Contains(s.output.String(), "sudo") {
		t.Errorf("the output has instructions for the real agent:\n%s", s.output.String())
	}
}

func TestTokenIsKept(t *testing.T) {
	s := newSimulator(t)
	s.start()
	s.backend.Answer(s.backend.NextCode(), "approved")
	first := s.backend.NextHeartbeat().Token
	s.backend.WaitUntilIdle()
	s.finish()
	s.backend.WaitUntilGone()

	s.start()
	if token := s.backend.NextHeartbeat().Token; token != first {
		t.Error("the second run used another token")
	}
	s.finish()
}

// Not even the folder of a real agent leads to its token.
func TestStateOfARealAgentIsNotUsed(t *testing.T) {
	const realToken = "shagt_real"
	s := newSimulator(t)
	s.backend.AddToken(realToken)
	realStore := tokenstore.New(t.TempDir())
	if err := realStore.Save(realToken); err != nil {
		t.Fatal(err)
	}
	t.Setenv("STATE_DIR", realStore.Dir())
	t.Setenv("SERVERHELM_URL", "https://real.test")

	s.start("--state-dir", realStore.Dir())
	s.backend.Answer(s.backend.NextCode(), "approved")
	if token := s.backend.NextHeartbeat().Token; token == realToken {
		t.Error("the token of the real agent was used")
	}
	s.finish()
	if token, err := realStore.Load(); err != nil || token != realToken {
		t.Errorf("the token of the real agent was changed: %v", err)
	}
	if _, err := tokenstore.New(filepath.Join(realStore.Dir(), "agent-sim")).Load(); err != nil {
		t.Errorf("the token is not in the folder of the simulator: %v", err)
	}
}

// The backend must see a service go down without a command of its own.
func TestServiceStopsFromOutside(t *testing.T) {
	s := startPaired(t, "--fail-rate", "1") // concerns only commands
	write := func(line string) {
		t.Helper()
		if _, err := io.WriteString(s.console, line+"\n"); err != nil {
			t.Fatal(err)
		}
	}
	s.block(connected)
	write("stop minecraft")
	s.advance(connected+1, time.Second)
	s.wantStatus("minecraft", "stopped")
	s.block(connected)
	write("  start   minecraft ")
	s.advance(connected+1, time.Second)
	s.wantStatus("minecraft", "running")

	write("")
	for i, line := range []string{"stop", "stop unknown", "restart minecraft", "stop minecraft now"} {
		write(line)
		s.output.WaitFor(t, "✗ Anlaşılamadı", i+1)
	}

	// Without a console, for example in the background, it goes on.
	if err := s.console.Close(); err != nil {
		t.Fatal(err)
	}
	for len(s.backend.Heartbeats) > 0 {
		s.backend.NextHeartbeat()
	}
	s.advance(connected, 30*time.Second)
	s.backend.NextHeartbeat()
	if n := len(s.backend.Results); n != 0 {
		t.Errorf("%d command results", n)
	}
	s.finish()
}

// The list that is being sent does not know the change yet.
func TestChangeWhileAListIsSent(t *testing.T) {
	s := startPaired(t)
	s.backend.Fail("/services", func(w http.ResponseWriter, r *http.Request, next http.Handler) {
		_, _ = io.WriteString(s.console, "stop minecraft\n")
		s.output.WaitFor(t, "minecraft dışarıdan durduruldu", 1)
		next.ServeHTTP(w, r)
	})
	s.advance(connected, time.Minute)
	s.wantStatus("minecraft", "running")
	s.advance(connected+1, time.Second)
	s.wantStatus("minecraft", "stopped")
	s.finish()
}

func TestFailRate(t *testing.T) {
	s := startPaired(t, "--fail-rate", "1")
	for _, action := range []string{"stop", "start", "restart", "logs_tail"} {
		s.queue(action, action, "minecraft")
		if message, _ := s.wantResult(action, "failed")["message"].(string); !strings.Contains(message, "--fail-rate") {
			t.Errorf("message = %q", message)
		}
	}
	s.advance(connected, time.Minute)
	s.wantStatus("minecraft", "running")
	s.finish()

	// The share in between, straight on the engine: a running service that is
	// started needs no time.
	services := newEngine(s.clock, 0.3)
	failed := 0
	for range 1000 {
		if services.execute(s.ctx, "minecraft", true) != nil {
			failed++
		}
	}
	if failed < 200 || failed > 400 {
		t.Errorf("%d of 1000 commands failed, want about 300", failed)
	}
}

func TestOfflineAfter(t *testing.T) {
	s := newSimulator(t)
	s.backend.Fail("/heartbeat", apitest.Unavailable)
	s.start("--offline-after", "2m")
	code := s.backend.NextCode()
	s.clock.Advance(5 * time.Minute)
	s.backend.Answer(code, "approved")
	// Neither the pairing nor the time until the first heartbeat counts.
	s.advance(connected, 2*time.Second)
	s.backend.WaitUntilIdle()
	s.advance(connected+1, 119*time.Second)
	s.backend.NextHeartbeat()
	s.backend.NextHeartbeat()
	select {
	case <-s.done:
		t.Fatal("the simulator ended too early")
	default:
	}
	s.advance(connected+1, time.Second)
	s.wantExit(0)
	if !strings.Contains(s.output.String(), "Çevrimdışı oldu (--offline-after)") {
		t.Errorf("output:\n%s", s.output.String())
	}
	s.block(0)
}

func TestMetrics(t *testing.T) {
	t.Run("fixed CPU", func(t *testing.T) {
		s := startPaired(t, "--cpu", "95.5")
		for range 12 { // longer than the 5 minutes of the default alert rules
			samples := s.backend.NextMetrics()
			if cpu := samples[0].(map[string]any)["cpu_pct"]; len(samples) != 1 || cpu != 95.5 {
				t.Errorf("samples = %v", samples)
			}
			s.advance(connected, 30*time.Second)
		}
		s.finish()
	})

	t.Run("without options", func(t *testing.T) {
		start := time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)
		seen := make(map[float64]bool)
		for i := range 24 * 120 {
			now := start.Add(time.Duration(i) * 30 * time.Second)
			got := sample(now, changingCPU)
			seen[got.CPUPct] = true
			// The thresholds of the default alert rules are 90, 85, 90 and 75.
			if got.CPUPct < 10 || got.CPUPct > 60 || got.MemPct < 10 || got.MemPct > 80 ||
				got.DiskPct < 10 || got.DiskPct > 80 || *got.TempC < 20 || *got.TempC > 70 ||
				got.NetRxBps <= 0 || got.NetTxBps <= 0 || !got.TS.Equal(now) {
				t.Fatalf("sample = %+v", got)
			}
		}
		if len(seen) < 20 {
			t.Errorf("only %d different CPU values in a day", len(seen))
		}
	})

	t.Run("backend without the endpoint", func(t *testing.T) {
		s := newSimulator(t)
		s.backend.Fail("/metrics", apitest.Unavailable, apitest.Unavailable)
		s.start()
		s.backend.Answer(s.backend.NextCode(), "approved")
		for range 2 {
			s.advance(connected, 30*time.Second)
		}
		s.backend.NextMetrics()
		s.finish()
		if n := strings.Count(s.output.String(), "metrics were not delivered"); n != 1 {
			t.Errorf("%d warnings, want 1", n)
		}
	})
}

func TestOptions(t *testing.T) {
	run := func(args string) (int, string, string) {
		var stdout, stderr apitest.Output
		ctx, cancel := context.WithCancel(context.Background())
		cancel() // valid options lead to a normal stop
		a := &app{
			stdin:    strings.NewReader(""),
			stdout:   terminal.Stream{Writer: &stdout},
			stderr:   terminal.Stream{Writer: &stderr},
			clock:    clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
			stateDir: t.TempDir(),
		}
		code := a.run(ctx, strings.Fields(args))
		return code, stdout.String(), stderr.String()
	}
	for _, args := range []string{"", "--cpu 0", "--cpu 100", "--fail-rate 0", "--fail-rate 1 --offline-after 90s --cpu 95"} {
		if code, _, stderr := run(args); code != 0 || stderr != "" {
			t.Errorf("%q: code %d, stderr %q", args, code, stderr)
		}
	}
	for _, args := range []string{
		"pair", "--bogus", "--url", "--cpu 101", "--cpu -1", "--cpu NaN", "--cpu high", "--fail-rate 1.1", "--fail-rate -0.1",
		"--fail-rate NaN", "--fail-rate 30%", "--offline-after -1s", "--offline-after 5", "--cpu 5 extra",
	} {
		if code, stdout, stderr := run(args); code != 2 || stdout != "" || stderr != usageText+"\n" {
			t.Errorf("%q: code %d, stdout %q, stderr %q", args, code, stdout, stderr)
		}
	}
	for _, args := range []string{"--url http://example.test", "--url localhost:8080"} {
		if code, _, stderr := run(args); code != 2 || !strings.HasPrefix(stderr, "✗ Adres geçersiz.") {
			t.Errorf("%q: code %d, stderr %q", args, code, stderr)
		}
	}
	if code, stdout, stderr := run("--help"); code != 0 || stdout != usageText+"\n" || stderr != "" {
		t.Errorf("--help: code %d, stdout %q, stderr %q", code, stdout, stderr)
	}
}

func TestPairingProblems(t *testing.T) {
	tests := []struct {
		name  string
		begin func(s *simulator)
		want  string
	}{
		{"backend is down", func(s *simulator) { s.backend.Stop(); s.start() }, "✗ Sunucuya ulaşılamadı: http://localhost:"},
		{"too many codes", func(s *simulator) {
			s.backend.RejectPairing(api.CodeRateLimited, "Çok fazla deneme yaptın.")
			s.start()
		}, "✗ Çok fazla deneme yaptın.\n"},
		{"code expired", func(s *simulator) {
			s.start()
			s.backend.Answer(s.backend.NextCode(), "expired")
		}, "✗ Kodun süresi doldu."},
		{"token lost", func(s *simulator) {
			s.start()
			s.backend.Answer(s.backend.NextCode(), "lost")
			s.advance(1, 2*time.Second)
		}, "✗ Eşleştirme onaylandı ama anahtar alınamadı."},
		{"unusable folder", func(s *simulator) {
			file := filepath.Join(s.stateDir, "file")
			if err := os.WriteFile(file, nil, 0o600); err != nil {
				s.t.Fatal(err)
			}
			s.start("--state-dir", file)
		}, "✗ Durum klasörü kullanılamıyor: "},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			s := newSimulator(t)
			tt.begin(s)
			s.wantExit(1)
			if !strings.Contains(s.output.String(), tt.want) {
				t.Errorf("output:\n%s", s.output.String())
			}
		})
	}

	t.Run("stopped while waiting", func(t *testing.T) {
		s := newSimulator(t)
		s.start()
		s.backend.NextCode()
		s.finish()
	})
}
