package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"strconv"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/command"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/metrics"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/pair"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/ping"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

func (a *app) pair(ctx context.Context, env *environment) int {
	command := pair.Command{
		Flow:      pair.Flow{Client: env.client, Clock: a.clock},
		Store:     env.store,
		Info:      api.PairStartRequest{Version: version, OSInfo: a.host.OSInfo()},
		ServerURL: env.config.ServerURL,
		Force:     env.force,
		In:        a.stdin,
		Out:       a.stdout,
		Err:       a.stderr,
	}
	return command.Run(ctx)
}

// runAgent works until ctx is done, which systemd requests with SIGTERM.
func (a *app) runAgent(ctx context.Context, env *environment) int {
	logger := slog.New(slog.NewJSONHandler(a.stdout, nil))
	logger.Info("agent started", "version", version, "server_url", env.config.ServerURL)

	engine := a.engine(env)
	serverClock := clock.NewServer(a.clock)
	source := &metrics.Recorder{Source: a.metrics(env.config.DiskPath)}
	meter := ping.New(env.client.ServerURL(), a.clock)
	runner := session.Runner{
		Client: env.client,
		Store:  env.store,
		Clock:  a.clock,
		Logger: logger,
		Tasks: []session.Task{
			session.Heartbeat(a.clock, serverClock, logger, func() api.HeartbeatRequest {
				return api.HeartbeatRequest{Version: version, OSInfo: a.host.OSInfo(), BootedAt: a.host.BootedAt(), System: a.system(ctx, meter, source)}
			}),
			docker.Sync(engine, a.clock, logger),
			metrics.Run(source, a.clock, logger),
			command.Run(engine, a.clock, serverClock, logger),
		},
	}
	runner.Run(ctx)

	logger.Info("agent stopped")
	return exitOK
}

// system must not wait for anything, because it is part of every heartbeat.
func (a *app) system(ctx context.Context, meter *ping.Meter, source *metrics.Recorder) api.HostSystem {
	s := api.HostSystem{PingMS: meter.Next(ctx), Power: a.host.Power(), RebootRequired: a.host.RebootRequired()}
	memory, disk := source.Amounts()
	if memory != nil {
		s.MemUsedBytes, s.MemTotalBytes = &memory.Used, &memory.Total
	}
	if disk != nil {
		s.DiskUsedBytes, s.DiskTotalBytes = &disk.Used, &disk.Total
	}
	return s
}

// status sends no heartbeat, because that would show a stopped agent as online.
func (a *app) status(ctx context.Context, env *environment) int {
	_, err := env.store.Load()
	paired := err == nil
	if err != nil && !errors.Is(err, tokenstore.ErrNoToken) {
		// Claiming "yok" would be wrong: the state directory is private to the
		// service user.
		a.stderr.Fail(fmt.Sprintf("Anahtar okunamadı: %s. Komutu sudo ile çalıştır.", env.store.Dir()))
		return exitFailed
	}

	a.statusLine("Sürüm", version)
	a.statusLine("Sunucu adresi", env.config.ServerURL)
	if paired {
		a.statusLine("Eşleşme", "var")
	} else {
		a.statusLine("Eşleşme", "yok")
	}
	if services, err := docker.Services(ctx, a.engine(env)); err == nil {
		a.statusLine("Docker", "erişilebilir")
		a.statusLine("Görünen konteyner", strconv.Itoa(len(services)))
	} else {
		a.statusLine("Docker", "ulaşılamıyor")
		a.statusLine("Görünen konteyner", "-") // not 0, the number is unknown
	}

	if err := env.client.Health(ctx); err != nil {
		a.stderr.Fail("Sunucuya ulaşılamadı: " + env.config.ServerURL)
		return exitFailed
	}
	if !paired {
		return exitFailed
	}
	return exitOK
}

func (a *app) statusLine(label, value string) {
	// Wide enough for the longest label, "Görünen konteyner:".
	fmt.Fprintf(a.stdout, "%-20s %s\n", label+":", value)
}
