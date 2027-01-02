// Command server is the ServerHelm backend.
package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"syscall"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/config"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/longpoll"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/mail"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/migrate"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/push"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/seed"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/web"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/worker"
)

const (
	backgroundWorkers  = 4
	backgroundCapacity = 256

	offlineCheckInterval = 10 * time.Second
	timeoutCheckInterval = 10 * time.Second
	alertCheckInterval   = 10 * time.Second
	pushInterval         = 2 * time.Second
	rollupInterval       = 5 * time.Minute
	cleanupInterval      = time.Hour
	// cleanupBatchSize keeps the statements of the cleanup short.
	cleanupBatchSize = 1000
	// restartGrace gives agents time to reconnect after a backend restart, before
	// their silence counts.
	restartGrace = 90 * time.Second
)

const usageText = "usage: server <serve|migrate up|migrate down [steps]|seed|delete-account <user id>>"

func main() {
	os.Exit(run(os.Args[1:], os.Stderr))
}

func run(args []string, stderr io.Writer) int {
	if len(args) == 0 {
		fmt.Fprintln(stderr, usageText)
		return 2
	}

	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	slog.SetDefault(logger)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	var err error
	switch args[0] {
	case "serve":
		if len(args) != 1 {
			fmt.Fprintln(stderr, usageText)
			return 2
		}
		err = serve(ctx, logger)
	case "migrate":
		var ok bool
		ok, err = runMigrate(ctx, args[1:], stderr)
		if !ok {
			return 2
		}
	case "seed":
		if len(args) != 1 {
			fmt.Fprintln(stderr, usageText)
			return 2
		}
		err = runSeed(ctx, logger)
	case "delete-account":
		if len(args) != 2 {
			fmt.Fprintln(stderr, usageText)
			return 2
		}
		userID, parseErr := uuid.Parse(args[1])
		if parseErr != nil {
			fmt.Fprintln(stderr, usageText)
			return 2
		}
		err = runDeleteAccount(ctx, userID, logger)
	default:
		fmt.Fprintln(stderr, usageText)
		return 2
	}

	if err != nil {
		logger.Error("command failed", "command", args[0], "error", err)
		return 1
	}
	return 0
}

func runMigrate(ctx context.Context, args []string, stderr io.Writer) (bool, error) {
	if len(args) < 1 || len(args) > 2 {
		fmt.Fprintln(stderr, usageText)
		return false, nil
	}
	dir := args[0]
	if dir != "up" && dir != "down" {
		fmt.Fprintln(stderr, usageText)
		return false, nil
	}

	var steps int
	if len(args) == 2 {
		if dir != "down" {
			fmt.Fprintln(stderr, usageText)
			return false, nil
		}
		n, err := strconv.Atoi(args[1])
		if err != nil || n <= 0 {
			fmt.Fprintln(stderr, usageText)
			return false, nil
		}
		steps = n
	}

	cfg, err := config.Load()
	if err != nil {
		return true, fmt.Errorf("load config: %w", err)
	}
	pool, err := pgxpool.New(ctx, cfg.DatabaseURL)
	if err != nil {
		return true, fmt.Errorf("create database pool: %w", err)
	}
	defer pool.Close()

	if dir == "up" {
		if err := migrate.Up(ctx, pool, "public"); err != nil {
			return true, fmt.Errorf("migrate up: %w", err)
		}
		return true, nil
	}
	if steps > 0 {
		if err := migrate.Steps(ctx, pool, "public", -steps); err != nil {
			return true, fmt.Errorf("migrate down %d: %w", steps, err)
		}
		return true, nil
	}
	if err := migrate.Down(ctx, pool, "public"); err != nil {
		return true, fmt.Errorf("migrate down: %w", err)
	}
	return true, nil
}

func runSeed(ctx context.Context, logger *slog.Logger) error {
	cfg, err := config.Load()
	if err != nil {
		return fmt.Errorf("load config: %w", err)
	}
	if cfg.AppEnv == "production" {
		return seed.ErrProductionForbidden
	}

	pool, err := pgxpool.New(ctx, cfg.DatabaseURL)
	if err != nil {
		return fmt.Errorf("create database pool: %w", err)
	}
	defer pool.Close()

	if err := seed.Run(ctx, pool, cfg.AppEnv); err != nil {
		return fmt.Errorf("run seed: %w", err)
	}
	logger.Info("development seed applied")
	return nil
}

// runDeleteAccount deletes an account that an old backup brought back.
func runDeleteAccount(ctx context.Context, userID uuid.UUID, logger *slog.Logger) error {
	cfg, err := config.Load()
	if err != nil {
		return fmt.Errorf("load config: %w", err)
	}
	pool, err := pgxpool.New(ctx, cfg.DatabaseURL)
	if err != nil {
		return fmt.Errorf("create database pool: %w", err)
	}
	defer pool.Close()

	codes, err := token.NewCodeHasher(cfg.TokenPepper)
	if err != nil {
		return fmt.Errorf("set up code hashing: %w", err)
	}
	accounts, err := newAccounts(cfg, repository.NewStore(pool), codes, nil)
	if err != nil {
		return fmt.Errorf("set up accounts: %w", err)
	}
	if err := accounts.DeleteAccountAsOperator(ctx, userID); err != nil {
		return fmt.Errorf("delete account: %w", err)
	}
	logger.Info("account deleted", "user_id", userID)
	return nil
}

func newAccounts(cfg config.Config, store *repository.Store, codes *token.CodeHasher, background service.Background) (*service.Accounts, error) {
	clk := clock.System{}
	access, err := token.NewAccessTokens(cfg.JWTSecret, cfg.AccessTokenTTL, clk)
	if err != nil {
		return nil, err
	}
	sender, err := mail.NewSMTPSender(mail.SMTPConfig{
		Host:     cfg.SMTPHost,
		Port:     cfg.SMTPPort,
		Username: cfg.SMTPUsername,
		Password: cfg.SMTPPassword,
		From:     cfg.SMTPFrom,
	}, clk)
	if err != nil {
		return nil, err
	}
	return service.NewAccounts(service.AccountsConfig{
		Store:           store,
		Clock:           clk,
		AccessTokens:    access,
		Codes:           codes,
		Mailer:          mail.NewRetrier(sender),
		Background:      background,
		PublicBaseURL:   cfg.PublicBaseURL,
		RefreshTokenTTL: cfg.RefreshTokenTTL,
	})
}

// offlineJob runs offline detection, see docs/03-mimari.md.
func offlineJob(detect func(ctx context.Context) error) worker.Job {
	return worker.Job{Name: "offline detection", Interval: offlineCheckInterval, InitialDelay: restartGrace, Run: detect}
}

// alertJob runs the alert engine, see docs/moduller/uyarilar-ve-bildirimler.md.
func alertJob(evaluate func(ctx context.Context) error) worker.Job {
	return worker.Job{Name: "alert engine", Interval: alertCheckInterval, InitialDelay: restartGrace, Run: evaluate}
}

// pushJob sends the pushes that wait. Its short interval is part of the 30 seconds in
// which the stop of a service must reach a phone (NFR-02).
func pushJob(send func(ctx context.Context) error) worker.Job {
	return worker.Job{Name: "push sender", Interval: pushInterval, Run: send}
}

// newPushSender returns the sender that PUSH_MODE asks for.
func newPushSender(cfg config.Config, logger *slog.Logger) (push.Sender, error) {
	if cfg.PushMode != "fcm" {
		return push.NewLogSender(logger), nil
	}
	credentials, err := os.ReadFile(cfg.FCMCredentialsFile)
	if err != nil {
		return nil, fmt.Errorf("read FCM_CREDENTIALS_FILE: %w", err)
	}
	return push.NewFCM(push.FCMConfig{Credentials: credentials, Clock: clock.System{}})
}

// commandTimeoutJob ends overdue commands. It does not wait after a start: commands
// expire at a fixed time, whether or not the backend was running.
func commandTimeoutJob(timeout func(ctx context.Context) error) worker.Job {
	return worker.Job{Name: "command timeout", Interval: timeoutCheckInterval, Run: timeout}
}

// rollupJob summarizes metrics by the hour.
func rollupJob(rollUp func(ctx context.Context) error) worker.Job {
	return worker.Job{Name: "metric rollup", Interval: rollupInterval, Run: rollUp}
}

// cleanupJob removes expired data. It also runs at every start, because the backend may
// never be up for a whole interval.
func cleanupJob(clean func(ctx context.Context) error) worker.Job {
	return worker.Job{Name: "cleanup", Interval: cleanupInterval, Run: clean}
}

// newHTTPServer returns a server whose shutdown ends the waits in polls. It sets no
// ReadTimeout or WriteTimeout: one that is not longer than longpoll.MaxWait would
// cut waiting requests.
func newHTTPServer(addr string, h http.Handler, polls *longpoll.Hub) *http.Server {
	srv := &http.Server{
		Addr:              addr,
		Handler:           h,
		ReadHeaderTimeout: 10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}
	srv.RegisterOnShutdown(polls.Close)
	return srv
}

func serve(ctx context.Context, logger *slog.Logger) error {
	cfg, err := config.Load()
	if err != nil {
		return fmt.Errorf("load config: %w", err)
	}

	// pgxpool connects lazily, so the server starts even when the database is
	// down; /healthz then reports 503 until it comes back.
	pool, err := pgxpool.New(ctx, cfg.DatabaseURL)
	if err != nil {
		return fmt.Errorf("create database pool: %w", err)
	}
	defer pool.Close()

	if cfg.AppEnv == "production" {
		logger.Info("applying pending migrations")
		if err := migrate.Up(ctx, pool, "public"); err != nil {
			return fmt.Errorf("apply migrations: %w", err)
		}
	} else {
		pingCtx, cancel := context.WithTimeout(ctx, 3*time.Second)
		if err := pool.Ping(pingCtx); err != nil {
			logger.Warn("database is not reachable yet", "error", err)
		}
		cancel()
	}

	// Drained after the HTTP server stops, so accepted e-mails still go out.
	background := worker.NewQueue(logger, backgroundWorkers, backgroundCapacity)
	defer func() {
		drainCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		background.Close(drainCtx)
	}()

	store := repository.NewStore(pool)
	codes, err := token.NewCodeHasher(cfg.TokenPepper)
	if err != nil {
		return fmt.Errorf("set up code hashing: %w", err)
	}
	accounts, err := newAccounts(cfg, store, codes, background)
	if err != nil {
		return fmt.Errorf("set up accounts: %w", err)
	}
	polls := longpoll.NewHub(clock.System{})
	agents, err := service.NewAgents(service.AgentsConfig{
		Store:        store,
		Clock:        clock.System{},
		Codes:        codes,
		Polls:        polls,
		OfflineAfter: cfg.OfflineAfter,
	})
	if err != nil {
		return fmt.Errorf("set up agents: %w", err)
	}
	members, err := service.NewMembers(service.MembersConfig{
		Store: store, Clock: clock.System{}, Codes: codes, PublicBaseURL: cfg.PublicBaseURL,
	})
	if err != nil {
		return fmt.Errorf("set up members: %w", err)
	}
	commands, err := service.NewCommands(service.CommandsConfig{
		Store: store, Clock: clock.System{}, Polls: polls, TTL: cfg.CommandTTL, ExecTimeout: cfg.CommandExecTimeout,
	})
	if err != nil {
		return fmt.Errorf("set up commands: %w", err)
	}
	metrics := service.NewMetrics(store, clock.System{})
	alerts, err := service.NewAlerts(store, clock.System{}, cfg.OfflineAfter)
	if err != nil {
		return fmt.Errorf("set up alerts: %w", err)
	}
	terminals := service.NewTerminals(store, clock.System{}, polls, logger)
	defer terminals.Close() // before the pool closes; its records still have to be written
	pushSender, err := newPushSender(cfg, logger)
	if err != nil {
		return fmt.Errorf("set up push: %w", err)
	}
	cleanup, err := service.NewCleanup(store, clock.System{}, cleanupBatchSize)
	if err != nil {
		return fmt.Errorf("set up cleanup: %w", err)
	}
	pages, err := web.New(web.Config{
		PublicBaseURL: cfg.PublicBaseURL, AndroidPackage: cfg.AndroidPackage, AndroidCertSHA256: cfg.AndroidCertSHA256,
	})
	if err != nil {
		return fmt.Errorf("set up link pages: %w", err)
	}

	jobs := worker.NewRunner(logger)
	jobs.Register(offlineJob(agents.MarkSilentOffline))
	jobs.Register(commandTimeoutJob(commands.TimeoutOverdue))
	jobs.Register(alertJob(alerts.Evaluate))
	jobs.Register(pushJob(service.NewPushes(store, clock.System{}, pushSender).SendPending))
	jobs.Register(rollupJob(metrics.RollUp))
	jobs.Register(cleanupJob(cleanup.Run))
	jobsCtx, stopJobs := context.WithCancel(ctx)
	jobsDone := make(chan struct{})
	go func() {
		defer close(jobsDone)
		jobs.Run(jobsCtx)
	}()
	defer func() { // before the pool closes
		stopJobs()
		<-jobsDone
	}()

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", handler.Health(pool))
	pages.Register(mux)
	handler.NewAPI(handler.Config{
		Accounts:       accounts,
		Servers:        service.NewServers(store, clock.System{}, polls),
		Agents:         agents,
		Members:        members,
		Services:       service.NewServices(store, clock.System{}),
		Commands:       commands,
		Metrics:        metrics,
		Alerts:         alerts,
		Notifications:  service.NewNotifications(store, clock.System{}),
		Audit:          service.NewAudit(store, clock.System{}),
		Reports:        service.NewReports(store, clock.System{}),
		Terminals:      terminals,
		Clock:          clock.System{},
		TrustCFHeaders: cfg.TrustCFHeaders,
	}).Register(mux)

	handlerChain := httpx.RequestID(
		httpx.AccessLog(logger, clock.System{}, cfg.TrustCFHeaders)(
			httpx.Recover(logger)(mux),
		),
	)

	srv := newHTTPServer(cfg.HTTPAddr, handlerChain, polls)

	errCh := make(chan error, 1)
	go func() {
		logger.Info("http server listening", "addr", cfg.HTTPAddr, "env", cfg.AppEnv)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
		close(errCh)
	}()

	select {
	case err := <-errCh:
		if err != nil {
			return fmt.Errorf("http server: %w", err)
		}
		return nil
	case <-ctx.Done():
	}

	logger.Info("shutting down")
	shutdownCtx, cancelShutdown := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancelShutdown()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		return fmt.Errorf("shutdown http server: %w", err)
	}
	logger.Info("shutdown complete")
	return nil
}
