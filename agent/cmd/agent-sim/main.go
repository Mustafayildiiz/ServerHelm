// Command agent-sim is a tool for development and demos. It behaves like the
// agent of a server with a few services, but needs neither a server nor Docker.
// Everything that talks to the backend is the code of the real agent; only the
// Docker Engine and the metrics are made up.
package main

import (
	"bufio"
	"context"
	"errors"
	"flag"
	"io"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/command"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/docker"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/pair"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/session"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// Shown in the mobile app.
const (
	version = "sim"
	osInfo  = "Ubuntu 24.04 (simülatör)"
)

// stateSubdir keeps the token apart from that of a real agent, even if
// --state-dir names the folder of one.
const stateSubdir = "agent-sim"

const (
	exitOK     = 0
	exitFailed = 1
	exitUsage  = 2
)

const usageText = `Kullanım: agent-sim [seçenekler]

Gerçek sunucu ve Docker olmadan ajan gibi davranır: eşleşir, sahte metrik ve
servis gönderir, komutlara yanıt verir. --terminal ile sahte bir terminal de açar.

Seçenekler:
  --url ADRES           Backend adresi (varsayılan: http://localhost:8080)
  --cpu YÜZDE           CPU'yu bu değerde sabit tutar, 0-100
  --battery YÜZDE       Fişi çekilmiş bir laptop gibi davranır, 0-100
  --fail-rate ORAN      Komutların bu oranı başarısız olur, 0-1 (1: hepsi)
  --terminal            Terminali açar; kabuk yerine yazılanı geri yazar
  --offline-after SÜRE  Bağlandıktan bu süre sonra çevrimdışı olur, ör. 2m
  --state-dir KLASÖR    Anahtarın klasörü; içinde agent-sim klasörü açılır

Çalışırken yazılıp Enter'a basılan komutlar:
  stop SERVİS           Servis dışarıdan durdurulmuş gibi görünür
  start SERVİS          Servis dışarıdan başlatılmış gibi görünür`

// app holds what tests replace.
type app struct {
	stdin    io.Reader
	stdout   terminal.Stream
	stderr   terminal.Stream
	clock    clock.Clock
	stateDir string // default of --state-dir
}

type options struct {
	url          string
	stateDir     string
	cpu          float64 // percent or changingCPU
	battery      float64 // percent or noBattery
	failRate     float64
	offlineAfter time.Duration // 0 means never
	terminal     bool
}

func main() {
	os.Exit(realMain())
}

func realMain() int {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	configDir, err := os.UserConfigDir()
	if err != nil {
		configDir = os.TempDir()
	}
	a := &app{
		stdin:    os.Stdin,
		stdout:   terminal.NewStream(os.Stdout),
		stderr:   terminal.NewStream(os.Stderr),
		clock:    clock.System{},
		stateDir: filepath.Join(configDir, "serverhelm"),
	}
	return a.run(ctx, os.Args[1:])
}

func (a *app) run(ctx context.Context, args []string) int {
	opts := options{cpu: changingCPU, battery: noBattery}
	flags := flag.NewFlagSet("agent-sim", flag.ContinueOnError)
	flags.SetOutput(io.Discard)
	flags.StringVar(&opts.url, "url", "http://localhost:8080", "")
	flags.StringVar(&opts.stateDir, "state-dir", a.stateDir, "")
	flags.Func("cpu", "", numberUpTo(100, &opts.cpu))
	flags.Func("battery", "", numberUpTo(100, &opts.battery))
	flags.Func("fail-rate", "", numberUpTo(1, &opts.failRate))
	flags.DurationVar(&opts.offlineAfter, "offline-after", 0, "")
	flags.BoolVar(&opts.terminal, "terminal", false, "")
	err := flags.Parse(args)
	if errors.Is(err, flag.ErrHelp) {
		a.stdout.Println(usageText)
		return exitOK
	}
	if err != nil || flags.NArg() > 0 || opts.offlineAfter < 0 {
		a.stderr.Println(usageText)
		return exitUsage
	}
	client, err := api.New(opts.url, version)
	if err != nil {
		a.stderr.Fail("Adres geçersiz. Adres https:// ile başlamalı; http:// yalnızca localhost için kabul edilir.")
		return exitUsage
	}
	return a.simulate(ctx, client, opts)
}

// numberUpTo returns the parser of an option between 0 and maximum. NaN is
// refused as well.
func numberUpTo(maximum float64, target *float64) func(string) error {
	return func(text string) error {
		v, err := strconv.ParseFloat(text, 64)
		if err == nil && v >= 0 && v <= maximum {
			*target = v
			return nil
		}
		return errors.New("not a number in the allowed range")
	}
}

// simulate works until ctx is done or --offline-after ends it. It asks for a new
// pairing code whenever there is no usable token.
func (a *app) simulate(ctx context.Context, client *api.Client, opts options) int {
	stateDir := filepath.Join(opts.stateDir, stateSubdir)
	if os.MkdirAll(stateDir, 0o700) != nil {
		return a.unusableStateDir(stateDir)
	}
	store := tokenstore.New(stateDir)

	ctx, stop := context.WithCancel(ctx)
	defer stop()
	logger := slog.New(slog.NewJSONHandler(a.stdout, nil))
	logger.Info("simulator started", "server_url", opts.url, "state_dir", stateDir)

	services := newEngine(a.clock, opts.failRate)
	go a.readConsole(services)

	bootedAt := a.clock.Now()
	serverClock := clock.NewServer(a.clock)
	runner := session.Runner{
		Client: client,
		Store:  store,
		Clock:  a.clock,
		Logger: logger,
		Tasks: []session.Task{
			session.Heartbeat(a.clock, serverClock, logger, func() api.HeartbeatRequest {
				return api.HeartbeatRequest{Version: version, OSInfo: osInfo, BootedAt: &bootedAt, System: system(a.clock.Now(), opts.battery)}
			}),
			docker.Sync(services, a.clock, logger),
			command.Run(services, a.clock, serverClock, logger),
			sendMetrics(a.clock, logger, opts.cpu),
		},
	}
	if opts.terminal {
		runner.Tasks = append(runner.Tasks, echoTerminal(client, a.clock, logger))
	}
	if opts.offlineAfter > 0 {
		runner.Tasks = append(runner.Tasks, func(ctx context.Context, _ *api.AgentClient) error {
			// The first heartbeat tells the time of the backend.
			if err := serverClock.Wait(ctx); err != nil {
				return err
			}
			if err := clock.Sleep(ctx, a.clock, opts.offlineAfter); err != nil {
				return err
			}
			a.stdout.Println("Çevrimdışı oldu (--offline-after). Yeniden bağlanmak için simülatörü yeniden başlat.")
			stop()
			return ctx.Err()
		})
	}

	var revoked api.Secret
	for ctx.Err() == nil {
		token, err := store.Load()
		switch {
		case err != nil && !errors.Is(err, tokenstore.ErrNoToken):
			return a.unusableStateDir(stateDir)
		case err == nil && token != revoked:
			if runner.RunSession(ctx, token) {
				revoked = token
				a.stdout.Println("Ajan anahtarı geçersiz. Yeniden eşleştirme gerekiyor.")
			}
		default:
			if code := a.pair(ctx, client, store, opts.url); code != exitOK {
				return code
			}
		}
	}
	logger.Info("simulator stopped")
	return exitOK
}

// pair waits until somebody enters the code and saves the token. The exit code
// is exitOK if that worked or if ctx is done.
func (a *app) pair(ctx context.Context, client *api.Client, store *tokenstore.Store, serverURL string) int {
	// The backend sends the token only once.
	if store.CheckWritable() != nil {
		return a.unusableStateDir(store.Dir())
	}
	a.stdout.Println("Eşleştirme kodu isteniyor...")
	flow := pair.Flow{Client: client, Clock: a.clock}
	info := api.PairStartRequest{Version: version, OSInfo: osInfo}
	result, err := flow.Run(ctx, info, func(code string) { pair.ShowCode(a.stdout, code) })

	var apiErr *api.Error
	switch {
	case err == nil:
		if store.Save(result.Token) != nil {
			return a.unusableStateDir(store.Dir())
		}
		a.stdout.Success("Eşleştirildi: " + terminal.Printable(result.ServerName))
		return exitOK
	case ctx.Err() != nil:
		return exitOK
	case errors.Is(err, pair.ErrExpired):
		a.stderr.Fail("Kodun süresi doldu. Yeni kod için simülatörü yeniden başlat.")
	case errors.Is(err, pair.ErrTokenLost):
		a.stderr.Fail("Eşleştirme onaylandı ama anahtar alınamadı. Mobilde ajan anahtarını iptal et, sonra simülatörü yeniden başlat.")
	case errors.As(err, &apiErr) && apiErr.Message != "" && apiErr.Status < http.StatusInternalServerError:
		a.stderr.Fail(terminal.Printable(apiErr.Message))
	default:
		a.stderr.Fail("Sunucuya ulaşılamadı: " + serverURL)
	}
	return exitFailed
}

func (a *app) unusableStateDir(dir string) int {
	a.stderr.Fail("Durum klasörü kullanılamıyor: " + dir)
	return exitFailed
}

// readConsole changes services as if somebody used Docker directly on the
// server: the backend learns about it only from the next service list. When the
// input ends, the simulator goes on without it.
func (a *app) readConsole(services *engine) {
	lines := bufio.NewScanner(a.stdin)
	for lines.Scan() {
		words := strings.Fields(lines.Text())
		switch {
		case len(words) == 0:
		case len(words) == 2 && words[0] == "stop" && services.set(words[1], false):
			a.stdout.Success(words[1] + " dışarıdan durduruldu")
		case len(words) == 2 && words[0] == "start" && services.set(words[1], true):
			a.stdout.Success(words[1] + " dışarıdan başlatıldı")
		default:
			a.stdout.Fail("Anlaşılamadı. Örnek: stop minecraft veya start minecraft (servisler: minecraft, jellyfin, nextcloud)")
		}
	}
}
