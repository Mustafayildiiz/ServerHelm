package main

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"reflect"
	"testing"
	"testing/synctest"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/config"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/longpoll"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/push"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/worker"
)

func TestJobTimes(t *testing.T) {
	for name, c := range map[string]struct {
		job  func(run func(context.Context) error) worker.Job
		want []time.Duration
	}{
		// Agents that could not reach a stopped backend get 90 s to come back.
		"offline detection": {offlineJob, []time.Duration{90 * time.Second, 100 * time.Second, 110 * time.Second}},
		"alert engine":      {alertJob, []time.Duration{90 * time.Second, 100 * time.Second, 110 * time.Second}},
		"push sender":       {pushJob, []time.Duration{0, 2 * time.Second, 4 * time.Second}},
		"command timeouts":  {commandTimeoutJob, []time.Duration{0, 10 * time.Second, 20 * time.Second}},
		"metric rollup":     {rollupJob, []time.Duration{0, 5 * time.Minute, 10 * time.Minute}},
		"cleanup":           {cleanupJob, []time.Duration{0, time.Hour, 2 * time.Hour}},
	} {
		t.Run(name, func(t *testing.T) {
			synctest.Test(t, func(t *testing.T) {
				ctx, stop := context.WithCancel(t.Context())
				started := time.Now()
				var runs []time.Duration
				jobs := worker.NewRunner(nil)
				jobs.Register(c.job(func(context.Context) error {
					if runs = append(runs, time.Since(started)); len(runs) == len(c.want) {
						stop()
					}
					return nil
				}))
				jobs.Run(ctx)
				if !reflect.DeepEqual(runs, c.want) {
					t.Errorf("runs after %v, want %v", runs, c.want)
				}
			})
		})
	}
}

func TestNewPushSender(t *testing.T) {
	sender, err := newPushSender(config.Config{PushMode: "log"}, slog.Default())
	if _, ok := sender.(*push.LogSender); err != nil || !ok {
		t.Errorf("log: %T, err = %v", sender, err)
	}
	// Without its credentials the backend must not start and stay silent.
	file := filepath.Join(t.TempDir(), "fcm.json")
	if _, err := newPushSender(config.Config{PushMode: "fcm", FCMCredentialsFile: file}, slog.Default()); !errors.Is(err, os.ErrNotExist) {
		t.Errorf("fcm without a file: err = %v", err)
	}
	if err := os.WriteFile(file, []byte("{}"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := newPushSender(config.Config{PushMode: "fcm", FCMCredentialsFile: file}, slog.Default()); err == nil {
		t.Error("fcm with an empty key: no error")
	}
}

func TestShutdownEndsLongPolls(t *testing.T) {
	ctx, cancel := context.WithTimeout(t.Context(), 20*time.Second)
	defer cancel()
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	polls := longpoll.NewHub(clk)
	srv := newHTTPServer("", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		err := polls.Poll(r.Context(), uuid.New(), longpoll.MaxWait, func(context.Context) (bool, error) { return false, nil })
		if err != nil {
			t.Error(err)
		}
		_, _ = io.WriteString(w, "no news")
	}), polls)
	for name, timeout := range map[string]time.Duration{"ReadTimeout": srv.ReadTimeout, "WriteTimeout": srv.WriteTimeout} {
		if timeout != 0 && timeout <= longpoll.MaxWait {
			t.Errorf("%s = %v would cut a long-poll", name, timeout)
		}
	}

	var lc net.ListenConfig
	listener, err := lc.Listen(ctx, "tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	served := make(chan error, 1)
	go func() { served <- srv.Serve(listener) }()

	type answer struct {
		body string
		err  error
	}
	answers := make(chan answer, 1)
	go func() {
		req, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://"+listener.Addr().String(), http.NoBody)
		if err != nil {
			answers <- answer{err: err}
			return
		}
		res, err := http.DefaultClient.Do(req)
		if err != nil {
			answers <- answer{err: err}
			return
		}
		defer res.Body.Close()
		body, err := io.ReadAll(res.Body)
		answers <- answer{string(body), err}
	}()

	if err := clk.AwaitTimers(ctx, 1); err != nil {
		t.Fatal(err)
	}
	if err := srv.Shutdown(ctx); err != nil {
		t.Errorf("shutdown waited for the long-poll: %v", err)
	}
	if got := <-answers; got.err != nil || got.body != "no news" {
		t.Errorf("answer = %+v", got)
	}
	<-served
}
