package docker_test

import (
	"encoding/json"
	"fmt"
	"maps"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
)

// daemon is a Docker API that offers version 1.41 only, like Docker 20.10.
type daemon struct {
	t      *testing.T
	events chan string
}

func (d *daemon) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Api-Version", "1.41")
	path, versioned := strings.CutPrefix(r.URL.Path, "/v1.41")
	switch {
	case path == "/_ping":
		return
	case !versioned || r.Method != http.MethodGet:
		d.t.Errorf("unexpected request %s %s", r.Method, r.URL.Path)
		w.WriteHeader(http.StatusBadRequest)
	case path == "/containers/json":
		if r.URL.Query().Get("all") != "1" {
			d.t.Error("stopped containers were not requested")
		}
		d.wantFilters(r, map[string][]string{"label": {"serverhelm.enable=true"}})
		fmt.Fprint(w, `[{"Id":"0123abc","Names":["/minecraft"],"Labels":{"serverhelm.enable":"true"}}]`)
	case path == "/containers/0123abc/json":
		fmt.Fprint(w, `{
			"Id": "0123abc", "Name": "/minecraft", "Image": "sha256:4567",
			"State": {"Status": "running", "Running": true, "Health": {"Status": "unhealthy"}},
			"HostConfig": {"Memory": 2147483648},
			"Config": {"Image": "itzg/minecraft-server", "Env": ["RCON_PASSWORD=x"], "Labels": {"serverhelm.enable": "true", "serverhelm.kind": "game_server"}}
		}`)
	case path == "/events":
		d.wantFilters(r, map[string][]string{
			"label": {"serverhelm.enable=true"},
			"type":  {"container"},
			"event": {"create", "destroy", "die", "health_status", "pause", "rename", "restart", "start", "stop", "unpause", "update"},
		})
		flusher := http.NewResponseController(w)
		_ = flusher.Flush()
		for {
			select {
			case <-r.Context().Done():
				return
			case action := <-d.events:
				fmt.Fprintf(w, `{"Type":"container","Action":%q,"Actor":{"ID":"0123abc"}}`+"\n", action)
				_ = flusher.Flush()
			}
		}
	default:
		d.t.Errorf("unexpected request %s", r.URL)
		w.WriteHeader(http.StatusNotFound)
	}
}

func (d *daemon) wantFilters(r *http.Request, want map[string][]string) {
	var sent map[string]map[string]bool
	if err := json.Unmarshal([]byte(r.URL.Query().Get("filters")), &sent); err != nil {
		d.t.Errorf("filters of %s: %v", r.URL.Path, err)
	}
	got := make(map[string][]string)
	for term, values := range sent {
		got[term] = slices.Sorted(maps.Keys(values))
	}
	if !maps.EqualFunc(got, want, slices.Equal) {
		d.t.Errorf("filters of %s = %v, want %v", r.URL.Path, got, want)
	}
}

// The other tests use a fake engine; this one covers the requests that the
// official client sends for the same calls.
func TestSyncWithDockerClient(t *testing.T) {
	d := &daemon{t: t, events: make(chan string)}
	server := httptest.NewServer(d)
	defer server.Close()
	defer server.CloseClientConnections()

	backend := newBackend(t)
	st := startSync(t, docker.New(strings.Replace(server.URL, "http://", "tcp://", 1)), backend.URL())
	const want = `[{"external_ref":"minecraft","image":"itzg/minecraft-server","kind":"game_server","mem_limit_bytes":2147483648,"name":"minecraft","status":"unhealthy"}]`
	wantList := func() {
		t.Helper()
		got, err := json.Marshal(backend.NextServices())
		if err != nil || string(got) != want {
			t.Errorf("services = %s, error %v; want %s", got, err, want)
		}
	}
	wantList()
	st.waitFor(idle)
	d.events <- "health_status: unhealthy"
	st.advance(collecting, time.Second)
	wantList()
	st.waitFor(idle)

	server.CloseClientConnections()
	st.logs.WaitFor(t, dockerProblem, 1)
	st.advance(idle, 2*time.Second) // the first retry comes after at most 2 s
	wantList()
	st.waitFor(idle)

	st.stop()
	<-st.done
	st.waitFor(0)
	st.wantLogged("RCON_PASSWORD", 0)
}
