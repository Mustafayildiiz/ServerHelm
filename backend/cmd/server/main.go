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

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/config"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/handler"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/migrate"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/seed"
)

const usageText = "usage: server <serve|migrate up|migrate down [steps]|seed>"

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

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", handler.Health(pool))

	handlerChain := httpx.RequestID(
		httpx.AccessLog(logger, clock.System{}, cfg.TrustCFHeaders)(
			httpx.Recover(logger)(mux),
		),
	)

	srv := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           handlerChain,
		ReadHeaderTimeout: 10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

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
