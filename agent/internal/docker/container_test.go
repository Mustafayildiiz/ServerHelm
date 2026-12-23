package docker_test

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"reflect"
	"slices"
	"strings"
	"sync"
	"testing"
	"unicode/utf8"

	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/client"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/dockertest"
)

// A method that is not in the interface cannot be called by the agent. This
// list is part of the security design (docs/03-mimari.md); a longer one needs a
// decision, not just a change of the test.
func TestEngineOffersNothingElse(t *testing.T) {
	engine := reflect.TypeFor[docker.Engine]()
	var got []string
	for i := range engine.NumMethod() {
		got = append(got, engine.Method(i).Name)
	}
	want := []string{
		"ContainerInspect", "ContainerList", "ContainerLogs", "ContainerRestart", "ContainerStart", "ContainerStop",
		"Events",
	}
	if !slices.Equal(got, want) {
		t.Errorf("methods = %v, want %v", got, want)
	}
}

func TestFind(t *testing.T) {
	engine := dockertest.New(t,
		dockertest.Container{Name: "web", ID: "0123456789ab", Labels: labels(), State: container.StateRunning},
		dockertest.Container{Name: "private", ID: "abcdef012345", State: container.StateRunning},
		dockertest.Container{Name: "disabled", Labels: map[string]string{"serverhelm.enable": "false"}},
		dockertest.Container{Name: "other-case", Labels: map[string]string{"serverhelm.enable": "True"}},
	)
	tests := []struct {
		name string
		want error
	}{
		{"web", nil},
		{"missing", docker.ErrNotFound},
		{"private", docker.ErrNotLabeled},
		{"disabled", docker.ErrNotLabeled},
		{"other-case", docker.ErrNotLabeled},
		// Docker finds these as well, but a service is identified by its name.
		{"0123456789ab", docker.ErrNotFound},
		{"0123", docker.ErrNotFound},
		{"abcdef", docker.ErrNotFound},
	}
	for _, tt := range tests {
		c, err := docker.Find(testContext(t), engine, tt.name)
		if !errors.Is(err, tt.want) || (c != nil) != (tt.want == nil) {
			t.Errorf("%s: container %v, error %v; want %v", tt.name, c, err, tt.want)
		}
	}

	// These must not reach the Docker API, where they could be another path.
	calls := len(engine.Calls())
	for _, name := range []string{"", " ", "web ", "/web", "web/json?x=", "../images/x", "web\n", "web%2f", "-web", "konteyner-ı"} {
		if _, err := docker.Find(testContext(t), engine, name); !errors.Is(err, docker.ErrNotFound) {
			t.Errorf("%q: error %v", name, err)
		}
	}
	if got := engine.Calls(); len(got) != calls {
		t.Errorf("unusable names reached Docker: %v", got[calls:])
	}
}

func findWeb(t *testing.T, engine docker.Engine) *docker.Container {
	t.Helper()
	c, err := docker.Find(testContext(t), engine, "web")
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func TestActions(t *testing.T) {
	const running, exited = container.StateRunning, container.StateExited
	tests := []struct {
		call          string
		action        func(*docker.Container, context.Context) error
		before, after container.ContainerState
	}{
		{"start web", (*docker.Container).Start, exited, running},
		{"start web", (*docker.Container).Start, running, running},
		{"stop web 10s", (*docker.Container).Stop, running, exited},
		{"stop web 10s", (*docker.Container).Stop, exited, exited},
		{"restart web 10s", (*docker.Container).Restart, running, running},
		{"restart web 10s", (*docker.Container).Restart, exited, running},
	}
	for _, tt := range tests {
		t.Run(tt.call+" when "+string(tt.before), func(t *testing.T) {
			engine := dockertest.New(t, dockertest.Container{Name: "web", Labels: labels(), State: tt.before})
			if err := tt.action(findWeb(t, engine), testContext(t)); err != nil {
				t.Fatal(err)
			}
			if got := engine.Calls(); !slices.Equal(got, []string{"inspect web", tt.call}) {
				t.Errorf("calls = %q", got)
			}
			list, err := engine.ContainerInspect(testContext(t), "web", client.ContainerInspectOptions{})
			if err != nil || list.Container.State.Status != tt.after {
				t.Errorf("state = %v, error %v; want %s", list.Container.State, err, tt.after)
			}
		})
	}
}

// The label was checked on one container, so nothing may happen to another one
// that has the same name a moment later.
func TestReplacedContainerIsNotTouched(t *testing.T) {
	engine := dockertest.New(t, dockertest.Container{Name: "web", ID: "old", Labels: labels(), State: container.StateRunning})
	c := findWeb(t, engine)
	engine.Set(dockertest.Container{Name: "web", ID: "new", State: container.StateRunning})

	_, logsErr := c.Logs(testContext(t), 10)
	for _, err := range []error{c.Start(testContext(t)), c.Stop(testContext(t)), c.Restart(testContext(t)), logsErr} {
		var daemonErr *docker.DaemonError
		if !errors.As(err, &daemonErr) || daemonErr.Message != "No such container: old" {
			t.Errorf("error = %v", err)
		}
	}
	result, err := engine.ContainerInspect(testContext(t), "web", client.ContainerInspectOptions{})
	if err != nil || result.Container.State.Status != container.StateRunning {
		t.Errorf("state = %v, error %v", result.Container.State, err)
	}
}

// linesSince returns the lines from the given number to number 600.
func linesSince(first int) string {
	var b strings.Builder
	for i := first; i <= 600; i++ {
		fmt.Fprintf(&b, "line %d\n", i)
	}
	return b.String()
}

func TestLogs(t *testing.T) {
	out := func(texts ...string) []dockertest.Output {
		var outputs []dockertest.Output
		for _, text := range texts {
			outputs = append(outputs, dockertest.Output{Text: text})
		}
		return outputs
	}
	const limit = 64 * 1024
	tests := []struct {
		name      string
		logs      []dockertest.Output
		lines     int
		requested string // number of lines that Docker is asked for
		want      string
	}{
		{"nothing", nil, 10, "10", ""},
		{"both streams in order", []dockertest.Output{{Text: "a\n"}, {Stderr: true, Text: "b\n"}, {Text: "c\n"}}, 10, "10", "a\nb\nc\n"},
		{"without a final newline", out("a\nb\nc"), 2, "2", "b\nc"},
		{"empty lines count", out("a\n\n\n"), 2, "2", "\n\n"},
		{"windows newlines", out("a\r\nb\r\n"), 1, "1", "b\r\n"},
		{"exactly as many", out("a\nb\n"), 2, "2", "a\nb\n"},
		{"default", out(linesSince(1)), 0, "200", linesSince(401)},
		{"negative", out(linesSince(1)), -5, "200", linesSince(401)},
		{"at most 500 lines", out(linesSince(1)), 100000, "500", linesSince(101)},
		{"at most 64 KB", out(strings.Repeat("x", limit), "the end\n"), 500, "500", strings.Repeat("x", limit-8) + "the end\n"},
		{"64 KB in many pieces", out(slices.Repeat([]string{strings.Repeat("y", 1000)}, 1000)...), 500, "500", strings.Repeat("y", limit)},
		{"invalid UTF-8", out("a\xffb\xc3\n\xc4\xb1\xed\xa0\x80\n"), 10, "10", "ab\nı\n"},
		{"NUL", out("a\x00b\n"), 10, "10", "ab\n"},
		{"character on the 64 KB border", out(strings.Repeat("ş", limit/2) + "z"), 10, "10", strings.Repeat("ş", limit/2-1) + "z"},
		{"every other byte is invalid", out(strings.Repeat("a\xff", limit)), 10, "10", strings.Repeat("a", limit/2)},
	}
	for _, tt := range tests {
		for _, tty := range []bool{false, true} {
			t.Run(fmt.Sprintf("%s/tty=%t", tt.name, tty), func(t *testing.T) {
				engine := dockertest.New(t, dockertest.Container{Name: "web", Labels: labels(), TTY: tty, Logs: tt.logs})
				got, err := findWeb(t, engine).Logs(testContext(t), tt.lines)
				if err != nil {
					t.Fatal(err)
				}
				if got != tt.want {
					t.Errorf("got %d bytes, want %d; end: %q", len(got), len(tt.want), got[max(0, len(got)-40):])
				}
				if len(got) > limit || !utf8.ValidString(got) {
					t.Errorf("%d bytes, valid = %t", len(got), utf8.ValidString(got))
				}
				if call := engine.Calls()[1]; call != "logs web "+tt.requested {
					t.Errorf("call = %q", call)
				}
			})
		}
	}
}

// The other tests use a fake engine; this one covers the requests and the
// errors of the official client.
func TestActionsWithDockerClient(t *testing.T) {
	const id = "0123456789abcdef"
	var mu sync.Mutex // an interrupted request does not synchronize the two sides
	var requests []string
	var respond func(http.ResponseWriter)
	answerWith := func(f func(http.ResponseWriter)) {
		mu.Lock()
		defer mu.Unlock()
		requests, respond = nil, f
	}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Api-Version", "1.41")
		path := strings.TrimPrefix(r.URL.Path, "/v1.41")
		if path == "/_ping" {
			return
		}
		mu.Lock()
		requests = append(requests, strings.TrimSpace(r.Method+" "+path+" "+r.URL.RawQuery))
		answer := respond
		mu.Unlock()
		if path == "/containers/web/json" {
			w.Header().Set("Content-Type", "application/json")
			fmt.Fprintf(w, `{"Id":%q,"Name":"/web","Config":{"Labels":{"serverhelm.enable":"true"}}}`, id)
			return
		}
		answer(w)
	}))
	defer server.Close()
	engine := docker.New(strings.Replace(server.URL, "http://", "tcp://", 1))
	c := findWeb(t, engine)

	status := func(code int) func(http.ResponseWriter) {
		return func(w http.ResponseWriter) { w.WriteHeader(code) }
	}
	message := func(code int, text string) func(http.ResponseWriter) {
		return func(w http.ResponseWriter) {
			w.Header().Set("Content-Type", "application/json")
			w.WriteHeader(code)
			fmt.Fprintf(w, `{"message":%q}`, text)
		}
	}
	raw := func(text string) func(http.ResponseWriter) {
		return func(w http.ResponseWriter) { _, _ = io.WriteString(w, text) }
	}
	abort := func(http.ResponseWriter) { panic(http.ErrAbortHandler) }

	var logs string
	readLogs := func(c *docker.Container, ctx context.Context) (err error) {
		logs, err = c.Logs(ctx, 3)
		return err
	}
	const (
		start   = "POST /containers/" + id + "/start"
		stop    = "POST /containers/" + id + "/stop t=10"
		restart = "POST /containers/" + id + "/restart t=10"
		logsGet = "GET /containers/" + id + "/logs stderr=1&stdout=1&tail=3"
	)
	tests := []struct {
		name    string
		action  func(*docker.Container, context.Context) error
		respond func(http.ResponseWriter)
		request string
		want    string // message of Docker, "" for success, "-" without an answer
	}{
		{"start", (*docker.Container).Start, status(204), start, ""},
		{"start when running", (*docker.Container).Start, status(304), start, ""},
		{"start fails", (*docker.Container).Start, message(500, "port is already allocated"), start, "port is already allocated"},
		{"network of the container is missing", (*docker.Container).Start, message(404, "network x not found"), start, "network x not found"},
		{"start is interrupted", (*docker.Container).Start, abort, start, "-"},
		{"stop", (*docker.Container).Stop, status(204), stop, ""},
		{"stop when stopped", (*docker.Container).Stop, status(304), stop, ""},
		{"stop fails", (*docker.Container).Stop, message(409, "conflict"), stop, "conflict"},
		{"restart", (*docker.Container).Restart, status(204), restart, ""},
		{"restart fails", (*docker.Container).Restart, message(500, "no"), restart, "no"},
		{"logs", readLogs, raw("\x01\x00\x00\x00\x00\x00\x00\x02a\n\x02\x00\x00\x00\x00\x00\x00\x02b\n"), logsGet, ""},
		{"logs are not readable", readLogs, message(501, "logging driver does not support reading"), logsGet, "logging driver does not support reading"},
		{"logs end with an error", readLogs, raw("\x03\x00\x00\x00\x00\x00\x00\x03bad"), logsGet, "bad"},
		{"logs are interrupted", readLogs, func(w http.ResponseWriter) {
			raw("\x01\x00\x00\x00\x00\x00\x00\x02a\n")(w)
			_ = http.NewResponseController(w).Flush()
			abort(w)
		}, logsGet, "-"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			answerWith(tt.respond)
			err := tt.action(c, testContext(t))
			mu.Lock()
			got := slices.Clone(requests)
			mu.Unlock()
			if !slices.Equal(got, []string{tt.request}) {
				t.Errorf("requests = %q, want %q", got, tt.request)
			}
			var daemonErr *docker.DaemonError
			switch {
			case tt.want == "":
				if err != nil {
					t.Errorf("error = %v", err)
				}
			case tt.want == "-":
				if !errors.Is(err, docker.ErrUnreachable) {
					t.Errorf("error = %v, want ErrUnreachable", err)
				}
			case !errors.As(err, &daemonErr) || daemonErr.Message != tt.want:
				t.Errorf("error = %v, want the message %q", err, tt.want)
			}
		})
	}
	if logs != "" { // of the last, interrupted request
		t.Errorf("logs = %q", logs)
	}
	answerWith(raw("\x01\x00\x00\x00\x00\x00\x00\x02a\n\x02\x00\x00\x00\x00\x00\x00\x02b\n"))
	if err := readLogs(c, testContext(t)); err != nil || logs != "a\nb\n" {
		t.Errorf("logs = %q, error %v", logs, err)
	}

	server.Close()
	if _, err := docker.Find(testContext(t), engine, "web"); !errors.Is(err, docker.ErrUnreachable) {
		t.Errorf("find without Docker: %v", err)
	}
	if err := c.Stop(testContext(t)); !errors.Is(err, docker.ErrUnreachable) {
		t.Errorf("stop without Docker: %v", err)
	}
}

func TestFindErrors(t *testing.T) {
	engine := dockertest.New(t, dockertest.Container{Name: "web", Labels: labels()})
	engine.OnCall(func(context.Context, string) error { return dockertest.Error("no space left") })
	var daemonErr *docker.DaemonError
	if _, err := docker.Find(testContext(t), engine, "web"); !errors.As(err, &daemonErr) || daemonErr.Message != "no space left" {
		t.Errorf("error = %v", err)
	}
	engine.OnCall(func(context.Context, string) error { return context.DeadlineExceeded })
	if _, err := docker.Find(testContext(t), engine, "web"); !errors.Is(err, docker.ErrUnreachable) {
		t.Errorf("Docker does not answer: %v", err)
	}
	if _, err := docker.Find(testContext(t), docker.New("bogus"), "web"); !errors.Is(err, docker.ErrUnreachable) {
		t.Errorf("unusable address: %v", err)
	}
}
