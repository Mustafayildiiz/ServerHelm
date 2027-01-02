//go:build linux

package shell

import (
	"errors"
	"io"
	"os"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/account"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

func open(t *testing.T) *Shell {
	t.Helper()
	t.Setenv("SERVERHELM_URL", "https://backend.example.test")
	t.Setenv("SERVERHELM_SECRET", "shtrm_secret")
	user := account.User{Name: "tester", UID: os.Getuid(), Home: t.TempDir(), Shell: "/bin/bash"}
	s, err := Open(clock.System{}, user, "", 80, 24)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(s.Close)
	return s
}

func send(t *testing.T, s *Shell, text string) {
	t.Helper()
	if _, err := s.Write([]byte(text)); err != nil {
		t.Fatal(err)
	}
}

// readUntil returns the output up to and including text. An empty text reads everything.
func readUntil(t *testing.T, s *Shell, text string) string {
	t.Helper()
	done := make(chan string, 1)
	go func() {
		var out strings.Builder
		buf := make([]byte, 4096)
		for text == "" || !strings.Contains(out.String(), text) {
			n, err := s.Read(buf)
			out.Write(buf[:n])
			if errors.Is(err, io.EOF) {
				break
			}
		}
		done <- out.String()
	}()
	select {
	case out := <-done:
		if !strings.Contains(out, text) {
			t.Fatalf("no %q in %q", text, out)
		}
		return out
	case <-time.After(20 * time.Second):
		t.Fatalf("no %q in time", text)
		return ""
	}
}

func alive(pid int) bool {
	stat, err := os.ReadFile("/proc/" + strconv.Itoa(pid) + "/stat")
	return err == nil && syscall.Kill(pid, 0) == nil && !strings.Contains(string(stat), ") Z ")
}

func TestShell(t *testing.T) {
	s := open(t)
	// The quotes keep the echo of the line from matching.
	send(t, s, "stty size; tty; echo \"ser\"\"vice:[$(env | grep -ci serverhelm)] $TERM $LANG $0 şğı\"\n")
	out := readUntil(t, s, "şğı\r\n")
	for _, want := range []string{"24 80", "/dev/pts/", "service:[0] xterm-256color C.UTF-8 -bash şğı"} {
		if !strings.Contains(out, want) {
			t.Errorf("no %q in %q", want, out)
		}
	}
	if err := s.Resize(120, 40); err != nil {
		t.Fatal(err)
	}
	send(t, s, "stty size\n")
	readUntil(t, s, "40 120")
	send(t, s, "echo la\"\"st; exit\n")
	if rest := readUntil(t, s, ""); !strings.Contains(rest, "last\r\n") {
		t.Errorf("last output = %q", rest)
	}
}

func startJobs(t *testing.T, s *Shell) []int {
	t.Helper()
	send(t, s, "sleep 300 & echo jo\"\"b1:$!:; (trap '' HUP; exec sleep 301) & echo jo\"\"b2:$!: en\"\"d\n")
	out := readUntil(t, s, "end\r\n")
	var pids []int
	for _, name := range []string{"job1:", "job2:"} {
		_, rest, _ := strings.Cut(out, name)
		text, _, _ := strings.Cut(rest, ":")
		pid, err := strconv.Atoi(text)
		if err != nil || !alive(pid) {
			t.Fatalf("no running %s in %q", name, out)
		}
		pids = append(pids, pid)
	}
	return pids
}

// Jobs have process groups of their own, and the second one ignores SIGHUP.
func TestEverythingEndsWithTheShell(t *testing.T) {
	for name, end := range map[string]func(s *Shell){
		"closed": func(s *Shell) { s.Close() },
		"exit":   func(s *Shell) { _, _ = s.Write([]byte("disown -a; exit\n")); readUntil(t, s, "") },
	} {
		t.Run(name, func(t *testing.T) {
			s := open(t)
			pids := append(startJobs(t, s), s.pid)
			end(s)
			for range 40 {
				if !alive(pids[0]) && !alive(pids[1]) && !alive(pids[2]) {
					return
				}
				<-time.After(50 * time.Millisecond)
			}
			t.Errorf("still running: %v", pids)
		})
	}
}

func TestDeletingTakesAWholeLetter(t *testing.T) {
	s := open(t)
	send(t, s, "stty -a; echo en''d\n")
	if out := readUntil(t, s, "end"); !strings.Contains(out, " iutf8") || strings.Contains(out, "-iutf8") {
		t.Errorf("iutf8 is off:\n%s", out)
	}
}

func TestMissingShell(t *testing.T) {
	if _, err := Open(clock.System{}, account.User{Shell: "/does/not/exist", Home: "/"}, "", 80, 24); err == nil {
		t.Error("started")
	}
}
