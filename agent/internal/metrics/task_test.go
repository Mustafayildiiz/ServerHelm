package metrics_test

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"reflect"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/metrics"
)

const (
	token    = "shagt_metrics"
	interval = 30 * time.Second

	delivered       = "metrics delivered"
	deliveryProblem = "metrics were not delivered, retrying"
	refusalProblem  = "metrics were refused and are dropped"
	unreadable      = "metrics cannot be read"
	outdated        = "backend dropped samples"
)

var start = time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)

// source is a machine that is 25 % busy and receives 8000 bit/s.
type source struct {
	mu      sync.Mutex
	reading metrics.Reading
	err     error
}

func (s *source) Read(context.Context) (metrics.Reading, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.reading.CPU.Busy += 30
	s.reading.CPU.Total += 120
	traffic := s.reading.Network["eth0"]
	s.reading.Network = map[string]metrics.Traffic{"eth0": {Received: traffic.Received + 30_000, Sent: traffic.Sent}}
	return s.reading, s.err
}

func (s *source) set(change func(*source)) {
	s.mu.Lock()
	defer s.mu.Unlock()
	change(s)
}

// taskTest is a running task with everything needed to drive it.
type taskTest struct {
	t       *testing.T
	ctx     context.Context
	backend *apitest.Backend
	source  *source
	clock   *clock.Fake
	logs    apitest.Output
	stop    context.CancelFunc
	done    chan error
}

func startTask(t *testing.T) *taskTest {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 60*time.Second)
	t.Cleanup(cancel)
	tt := &taskTest{
		t: t, ctx: ctx, backend: apitest.New(t), clock: clock.NewFake(start), done: make(chan error, 1),
		source: &source{reading: metrics.Reading{MemPct: 61.2, DiskPct: 72}},
	}
	tt.backend.AddToken(token)
	client, err := api.New(tt.backend.URL(), "test")
	if err != nil {
		t.Fatal(err)
	}
	runCtx, stop := context.WithCancel(ctx)
	tt.stop = stop
	task := metrics.Run(tt.source, tt.clock, slog.New(slog.NewJSONHandler(&tt.logs, nil)))
	go func() { tt.done <- task(runCtx, client.Agent(token)) }()
	return tt
}

// settle waits until the task has nothing to do. It always has one timer.
func (tt *taskTest) settle() {
	tt.t.Helper()
	if err := tt.clock.BlockUntil(tt.ctx, 1); err != nil {
		tt.t.Fatalf("the task is not idle: %v; logs:\n%s", err, tt.logs.String())
	}
}

func (tt *taskTest) advance(d time.Duration) {
	tt.t.Helper()
	tt.settle()
	tt.clock.Advance(d)
	tt.settle()
}

// received returns the times of the samples in every request that was accepted
// since the last call, as seconds since the start.
func (tt *taskTest) received() [][]int {
	tt.t.Helper()
	tt.settle()
	var requests [][]int
	for len(tt.backend.Metrics) > 0 {
		var seconds []int
		for _, s := range tt.backend.NextMetrics() {
			at, err := time.Parse(time.RFC3339Nano, s.(map[string]any)["ts"].(string))
			if err != nil {
				tt.t.Fatal(err)
			}
			seconds = append(seconds, int(at.Sub(start)/time.Second))
		}
		requests = append(requests, seconds)
	}
	return requests
}

func (tt *taskTest) wantReceived(want ...[]int) {
	tt.t.Helper()
	if got := tt.received(); !reflect.DeepEqual(got, want) {
		tt.t.Errorf("received samples from %v, want %v; logs:\n%s", got, want, tt.logs.String())
	}
}

func (tt *taskTest) wantLogged(want map[string]int) {
	tt.t.Helper()
	for text, n := range want {
		if got := strings.Count(tt.logs.String(), text); got != n {
			tt.t.Errorf("%q logged %d times, want %d; logs:\n%s", text, got, n, tt.logs.String())
		}
	}
}

// finish stops the task. That is not a problem worth logging.
func (tt *taskTest) finish() {
	tt.t.Helper()
	warnings := strings.Count(tt.logs.String(), `"level":"WARN"`)
	tt.stop()
	if err := <-tt.done; !errors.Is(err, context.Canceled) {
		tt.t.Errorf("the task returned %v", err)
	}
	if err := tt.clock.BlockUntil(tt.ctx, 0); err != nil {
		tt.t.Error("a timer is still pending")
	}
	tt.wantLogged(map[string]int{`"level":"WARN"`: warnings, token: 0})
}

// answer replaces the response to a request that does not arrive.
func answer(status int) apitest.Fault {
	return func(w http.ResponseWriter, _ *http.Request, _ http.Handler) { w.WriteHeader(status) }
}

func TestSamplesEveryThirtySeconds(t *testing.T) {
	tt := startTask(t)
	temperature := 54.5
	tt.wantReceived()
	tt.advance(interval - time.Second)
	tt.wantReceived()
	tt.advance(time.Second)
	want := map[string]any{
		"ts": "2026-01-31T14:32:30Z", "cpu_pct": 25.0, "mem_pct": 61.2, "disk_pct": 72.0,
		"temp_c": nil, "net_rx_bps": 8000.0, "net_tx_bps": 0.0,
	}
	if got := tt.backend.NextMetrics(); len(got) != 1 || !reflect.DeepEqual(got[0], want) {
		t.Errorf("samples = %v, want %v", got, want)
	}

	tt.source.set(func(s *source) { s.reading.TempC = &temperature })
	tt.advance(interval)
	if got := tt.backend.NextMetrics(); len(got) != 1 || got[0].(map[string]any)["temp_c"] != 54.5 {
		t.Errorf("samples = %v, want one with 54.5 °C", got)
	}
	tt.advance(interval)
	tt.wantReceived([]int{90})
	tt.finish()
	// Without a sensor nothing is missing.
	tt.wantLogged(map[string]int{`"level":"WARN"`: 0, delivered: 1})
}

func TestLongOutage(t *testing.T) {
	tt := startTask(t)
	tt.advance(interval)
	tt.wantReceived([]int{30})

	var down atomic.Bool
	down.Store(true)
	outage := func(w http.ResponseWriter, r *http.Request, next http.Handler) {
		if down.Load() {
			apitest.Unavailable(w, r, next)
			return
		}
		next.ServeHTTP(w, r)
	}
	for range 1000 {
		tt.backend.Fail("/metrics", outage)
	}
	const samples = 130
	for range samples {
		tt.advance(interval)
	}
	tt.wantReceived()
	down.Store(false)
	tt.advance(interval)
	for len(tt.backend.Metrics) == 0 {
		tt.advance(interval) // the longest delay between attempts is a minute
	}

	requests := tt.received()
	var all []int
	for _, r := range requests {
		if len(r) > api.MaxSamplesPerRequest {
			t.Errorf("%d samples in one request", len(r))
		}
		all = append(all, r...)
	}
	last := int(tt.clock.Now().Sub(start) / time.Second)
	if len(requests) != 1 || len(all) != 120 || all[len(all)-1] != last {
		t.Fatalf("%d samples in %d requests, want the newest 120 up to %d s: %v", len(all), len(requests), last, all)
	}
	for i := range all[1:] {
		if all[i+1] != all[i]+30 {
			t.Fatalf("the samples are not in order: %v", all)
		}
	}
	tt.advance(interval)
	tt.wantReceived([]int{last + 30})
	tt.finish()
	tt.wantLogged(map[string]int{deliveryProblem: 1, delivered: 2})
}

// The first delay is at most two seconds, so a short problem costs nothing.
func TestRetry(t *testing.T) {
	for name, fault := range map[string]apitest.Fault{
		"proxy without backend": apitest.Unavailable,
		"lost request":          apitest.LostRequest,
		"rate limit":            answer(http.StatusTooManyRequests),
		"redirect":              answer(http.StatusFound),
		"unauthorized by proxy": answer(http.StatusUnauthorized),
		"forbidden by proxy":    answer(http.StatusForbidden),
		"not found by proxy":    answer(http.StatusNotFound),
	} {
		t.Run(name, func(t *testing.T) {
			tt := startTask(t)
			tt.backend.Fail("/metrics", fault)
			tt.advance(interval)
			tt.wantReceived()
			tt.advance(2 * time.Second)
			tt.wantReceived([]int{30})
			tt.advance(interval - 2*time.Second)
			tt.wantReceived([]int{60})
			tt.finish()
			tt.wantLogged(map[string]int{deliveryProblem: 1, refusalProblem: 0, delivered: 1})
		})
	}
}

// The backend recognizes samples by their time, so it has to stay the same.
func TestLostAnswer(t *testing.T) {
	tt := startTask(t)
	tt.backend.Fail("/metrics", apitest.LostAnswer)
	tt.advance(interval)
	first := tt.backend.NextMetrics()
	tt.advance(2 * time.Second)
	if second := tt.backend.NextMetrics(); !reflect.DeepEqual(first, second) {
		t.Errorf("sent %v again as %v", first, second)
	}
	tt.advance(interval - 2*time.Second)
	tt.wantReceived([]int{60})
	tt.finish()
}

// Samples are still taken between two attempts, and they do not cause one.
func TestSamplesDuringBackoff(t *testing.T) {
	tt := startTask(t)
	for range 7 {
		tt.backend.Fail("/metrics", apitest.Unavailable)
	}
	tt.advance(interval)
	for requests := range 6 { // delays of up to 2, 4, 8, 16, 32 and 60 seconds
		if got := tt.backend.Requests(); got != requests+1 {
			t.Fatalf("%d requests, want %d", got, requests+1)
		}
		for tt.backend.Requests() == requests+1 {
			tt.advance(time.Second)
		}
	}
	for len(tt.backend.Metrics) == 0 {
		tt.advance(time.Second)
	}
	got := tt.received()
	if len(got) != 1 || len(got[0]) < 3 || got[0][0] != 30 {
		t.Fatalf("received %v, want every sample since the start", got)
	}
	for i, at := range got[0] {
		if at != 30*(i+1) {
			t.Fatalf("received %v, want a sample every 30 seconds", got)
		}
	}
	tt.finish()
}

func TestRefusedSamplesDoNotBlock(t *testing.T) {
	for _, status := range []int{http.StatusBadRequest, http.StatusRequestEntityTooLarge, http.StatusUnprocessableEntity} {
		tt := startTask(t)
		tt.backend.Fail("/metrics", answer(status), answer(status))
		tt.advance(interval)
		tt.advance(interval)
		tt.wantReceived()
		tt.advance(interval)
		tt.wantReceived([]int{90})
		tt.finish()
		tt.wantLogged(map[string]int{refusalProblem: 1, deliveryProblem: 0, delivered: 1})
	}
}

func TestDroppedSamplesAreLoggedOnce(t *testing.T) {
	tt := startTask(t)
	dropped := func(w http.ResponseWriter, _ *http.Request, _ http.Handler) {
		apitest.WriteJSON(w, http.StatusOK, `{"accepted":0,"dropped":1}`)
	}
	tt.backend.Fail("/metrics", dropped, dropped)
	for range 3 {
		tt.advance(interval)
	}
	tt.wantReceived([]int{90})
	tt.finish()
	tt.wantLogged(map[string]int{outdated: 1})
}

func TestUnreadableMetrics(t *testing.T) {
	tt := startTask(t)
	tt.advance(interval)
	tt.source.set(func(s *source) { s.err = errors.New("read disk /mnt/gone") })
	for range 5 {
		tt.advance(interval)
	}
	tt.wantReceived([]int{30})
	tt.source.set(func(s *source) { s.err = nil })
	tt.advance(interval)
	tt.wantReceived([]int{210})
	tt.finish()
	tt.wantLogged(map[string]int{unreadable: 1, "read disk /mnt/gone": 1})
}

// NTP can correct the clock by hours after the start of a machine without a
// battery-backed clock. Only the sample over the jump is lost.
func TestClockIsSet(t *testing.T) {
	for name, jump := range map[string]time.Duration{"back": -3 * time.Hour, "ahead": 3 * time.Hour} {
		t.Run(name, func(t *testing.T) {
			tt := startTask(t)
			tt.advance(interval)
			tt.wantReceived([]int{30})
			tt.settle()
			tt.clock.Set(tt.clock.Now().Add(jump))
			at := 60 + int(jump/time.Second)
			tt.advance(interval)
			tt.wantReceived()
			tt.advance(interval)
			tt.wantReceived([]int{at + 30})
			tt.finish()
			tt.wantLogged(map[string]int{unreadable: 1})
		})
	}
}

func TestRevokedToken(t *testing.T) {
	tt := startTask(t)
	tt.settle()
	tt.backend.RevokeAll()
	tt.clock.Advance(interval)
	if err := <-tt.done; !api.IsRevoked(err) {
		t.Errorf("the task returned %v", err)
	}
	if n := tt.backend.Requests(); n != 1 {
		t.Errorf("%d requests, want 1", n)
	}
	tt.wantLogged(map[string]int{`"level":"WARN"`: 0})
}

func TestStopDuringARequest(t *testing.T) {
	tt := startTask(t)
	tt.backend.Fail("/metrics", func(_ http.ResponseWriter, r *http.Request, _ http.Handler) {
		// The server notices a closed connection only after reading the body.
		_, _ = io.Copy(io.Discard, r.Body)
		tt.stop()
		<-r.Context().Done()
	})
	tt.settle()
	tt.clock.Advance(interval)
	tt.finish()
	tt.wantLogged(map[string]int{`"level":"WARN"`: 0})
}
