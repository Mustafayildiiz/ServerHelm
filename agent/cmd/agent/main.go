// Command agent is the ServerHelm server agent.
package main

import (
	"context"
	"errors"
	"flag"
	"io"
	"os"
	"os/signal"
	"syscall"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/config"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/metrics"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/sysinfo"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// version is overridden at build time with -ldflags "-X main.version=...".
var version = "dev"

const (
	exitOK          = 0
	exitFailed      = 1
	exitUsage       = 2
	exitInterrupted = 130
)

const usageText = `Kullanım: serverhelm-agent <komut> [seçenekler]

Komutlar:
  pair      Ajanı bir sunucu kaydıyla eşleştirir
  run       Ajanı çalıştırır (systemd bunu kullanır)
  status    Ajanın durumunu yazar
  list      Konteynerleri ve telefonda görünüp görünmediklerini yazar
  add AD    Çalışan bir konteyneri telefonda gösterir
  remove AD add ile eklenen konteyneri listeden çıkarır
  terminal enable | disable | status
            Telefondan bu sunucuda terminal açılabilmesini sağlar, kapatır, gösterir
  version   Sürümü yazar

Seçenekler (pair, run, status, list, add, remove):
  --url ADRES           SERVERHELM_URL
  --state-dir KLASÖR    STATE_DIR
  --disk-path YOL       DISK_PATH
  --docker-host ADRES   DOCKER_HOST
  --force               pair: eşleştirilmiş ajanda onay sormaz
  --user AD             terminal enable: terminalin Linux kullanıcısı (varsayılan: sudo'yu çalıştıran)
  --yes                 terminal enable: onay sormaz

Öncelik: seçenek > ortam değişkeni > ` + config.DefaultFile

// app holds everything a command needs from outside, so that tests can replace
// it.
type app struct {
	stdin      io.Reader
	stdout     terminal.Stream
	stderr     terminal.Stream
	lookupEnv  func(string) (string, bool)
	configFile string
	clock      clock.Clock
	host       sysinfo.Host
	docker     func(host string) docker.Engine
	metrics    func(diskPath string) metrics.Source
	terminal   terminalHost
}

func main() {
	os.Exit(realMain())
}

func realMain() int {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	a := &app{
		stdin:      os.Stdin,
		stdout:     terminal.NewStream(os.Stdout),
		stderr:     terminal.NewStream(os.Stderr),
		lookupEnv:  os.LookupEnv,
		configFile: config.DefaultFile,
		clock:      clock.System{},
		host:       sysinfo.Host{FS: os.DirFS("/")},
		docker:     docker.New,
		metrics: func(diskPath string) metrics.Source {
			return &metrics.Host{FS: os.DirFS("/"), DiskPath: diskPath}
		},
		terminal: systemTerminal(),
	}
	return a.run(ctx, os.Args[1:])
}

func (a *app) run(ctx context.Context, args []string) int {
	if len(args) == 0 {
		return a.usage()
	}
	switch name, rest := args[0], args[1:]; name {
	case "pair":
		return a.withEnvironment(name, rest, func(env *environment) int { return a.pair(ctx, env) })
	case "run":
		return a.withEnvironment(name, rest, func(env *environment) int { return a.runAgent(ctx, env) })
	case "status":
		return a.withEnvironment(name, rest, func(env *environment) int { return a.status(ctx, env) })
	case "list":
		return a.withEnvironment(name, rest, func(env *environment) int { return a.list(ctx, env) })
	case "add":
		return a.withEnvironment(name, rest, func(env *environment) int { return a.add(ctx, env) })
	case "remove":
		return a.withEnvironment(name, rest, func(env *environment) int { return a.remove(ctx, env) })
	case "terminal":
		return a.terminalCommand(ctx, rest)
	case "version":
		if len(rest) > 0 {
			return a.usage()
		}
		a.stdout.Println("serverhelm-agent " + version)
		return exitOK
	case "help", "-h", "--help":
		a.stdout.Println(usageText)
		return exitOK
	default:
		return a.usage()
	}
}

func (a *app) usage() int {
	a.stderr.Println(usageText)
	return exitUsage
}

// environment is what the pair, run and status commands have in common.
type environment struct {
	config config.Config
	client *api.Client
	store  *tokenstore.Store
	force  bool
	name   string // the container of add and remove
	user   string // terminal enable
	yes    bool   // terminal enable
}

// withEnvironment parses the options of a command, loads the settings and calls
// command. It explains the problem itself when that fails.
func (a *app) withEnvironment(name string, args []string, command func(*environment) int) int {
	var env environment
	var serverURL, stateDir, diskPath, dockerHost string
	flags := flag.NewFlagSet(name, flag.ContinueOnError)
	flags.SetOutput(io.Discard)
	flags.StringVar(&serverURL, "url", "", "")
	flags.StringVar(&stateDir, "state-dir", "", "")
	flags.StringVar(&diskPath, "disk-path", "", "")
	flags.StringVar(&dockerHost, "docker-host", "", "")
	if name == "pair" {
		flags.BoolVar(&env.force, "force", false, "")
	}
	if name == terminalEnable {
		flags.StringVar(&env.user, "user", "", "")
		flags.BoolVar(&env.yes, "yes", false, "")
	}
	err := flags.Parse(args)
	if errors.Is(err, flag.ErrHelp) {
		a.stdout.Println(usageText)
		return exitOK
	}
	wanted := 0
	if name == "add" || name == "remove" {
		wanted = 1
	}
	if err != nil || flags.NArg() != wanted {
		return a.usage()
	}

	env.name = flags.Arg(0)

	env.config, err = config.Load(map[string]string{
		config.KeyServerURL:  serverURL,
		config.KeyStateDir:   stateDir,
		config.KeyDiskPath:   diskPath,
		config.KeyDockerHost: dockerHost,
	}, a.lookupEnv, a.configFile)
	if err == nil {
		env.client, err = api.New(env.config.ServerURL, version)
	}
	switch {
	case err == nil:
		env.store = tokenstore.New(env.config.StateDir)
		return command(&env)
	case errors.Is(err, config.ErrMissingURL):
		a.stderr.Fail("SERVERHELM_URL tanımlı değil. " + config.DefaultFile + " dosyasını kontrol et.")
	case errors.Is(err, config.ErrUnreadableFile):
		a.stderr.Fail(config.DefaultFile + " okunamadı. Komutu sudo ile çalıştır.")
	default:
		a.stderr.Fail("SERVERHELM_URL geçersiz. Adres https:// ile başlamalı; http:// yalnızca localhost için kabul edilir.")
	}
	return exitUsage
}
