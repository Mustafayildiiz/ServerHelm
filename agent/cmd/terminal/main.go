//go:build linux

// Command terminal opens shells for the terminals of the ServerHelm app. It is installed
// by "serverhelm-agent terminal enable" and runs as the Linux user chosen there, see
// docs/20-terminal.md.
package main

import (
	"context"
	"fmt"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/account"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/config"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/remote"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/shell"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// version is overridden at build time with -ldflags "-X main.version=...".
var version = "dev"

func main() {
	if len(os.Args) == 2 && os.Args[1] == "version" {
		fmt.Println("serverhelm-terminal " + version)
		return
	}
	if len(os.Args) != 1 {
		fmt.Fprintln(os.Stderr, "serverhelm-terminal systemd ile çalışır. Açmak için: sudo serverhelm-agent terminal enable")
		os.Exit(2)
	}
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "✗ "+err.Error())
		os.Exit(1)
	}
}

// run works until SIGTERM. Its settings come from the unit.
func run() error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	user, err := currentUser(os.Getuid())
	if err != nil {
		return err
	}
	client, err := api.New(os.Getenv(config.KeyServerURL), version)
	if err != nil {
		return fmt.Errorf("%s geçersiz veya tanımlı değil", config.KeyServerURL)
	}
	key, err := tokenstore.NewTerminal(os.Getenv("STATE_DIRECTORY")).Load()
	if err != nil {
		return fmt.Errorf("anahtar okunamadı: %w", err)
	}

	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	logger.Info("terminal program started", "version", version, "user", user.Name)
	runner := remote.Runner{
		Client: client, Key: key, Clock: clock.System{}, Logger: logger,
		Open: func(cols, rows int) (remote.Shell, error) {
			return shell.Open(clock.System{}, user, os.Getenv("LANG"), cols, rows)
		},
	}
	runner.Run(ctx)
	logger.Info("terminal program stopped")
	return nil
}

func currentUser(uid int) (account.User, error) {
	if uid == 0 {
		return account.User{}, fmt.Errorf("root olarak çalışmaz")
	}
	user, ok := account.LookupID(os.DirFS("/"), uid)
	if !ok {
		return account.User{}, fmt.Errorf("kullanıcı bulunamadı: uid %d", uid)
	}
	return user, nil
}
