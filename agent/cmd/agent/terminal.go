package main

import (
	"bufio"
	"context"
	_ "embed"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/account"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/systemd"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

const (
	terminalEnable = "terminal enable"
	terminalUnit   = "serverhelm-terminal.service"
)

//go:embed serverhelm-terminal.service
var terminalUnitFile string

// plainUserName is what can stand in a unit file without quotes.
var plainUserName = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_.-]*$`)

// units is the part of systemd that the terminal commands need.
type units interface {
	Install(ctx context.Context, name string, content []byte) error
	Remove(ctx context.Context, name string) error
	Active(ctx context.Context, name string) (bool, error)
}

// terminalHost is what the terminal commands change on the machine.
type terminalHost struct {
	units    units
	root     fs.FS // for /etc
	stateDir string
	program  string
	isRoot   bool
	// canAsk is false when nobody can answer a question.
	canAsk bool
	chown  func(name string, uid, gid int) error
}

func systemTerminal() terminalHost {
	return terminalHost{
		units:    systemd.Manager{Clock: clock.System{}},
		root:     os.DirFS("/"),
		stateDir: "/var/lib/serverhelm-terminal",
		program:  "/usr/local/bin/serverhelm-terminal",
		isRoot:   os.Geteuid() == 0,
		canAsk:   terminal.NewStream(os.Stdin).IsTerminal,
		chown:    os.Lchown,
	}
}

func (a *app) terminalCommand(ctx context.Context, args []string) int {
	if len(args) == 0 {
		return a.usage()
	}
	switch name, rest := args[0], args[1:]; name {
	case "enable":
		return a.withEnvironment(terminalEnable, rest, func(env *environment) int { return a.enableTerminal(ctx, env) })
	case "disable":
		if !a.terminal.isRoot {
			return a.needRoot()
		}
		// First here, so that no mistake in the settings keeps it open.
		if code := a.removeTerminal(ctx); code != exitOK {
			return code
		}
		return a.withEnvironment("terminal disable", rest, func(env *environment) int { return a.revokeTerminal(ctx, env) })
	case "status":
		if len(rest) > 0 {
			return a.usage()
		}
		return a.terminalStatus(ctx)
	default:
		return a.usage()
	}
}

func (a *app) needRoot() int {
	a.stderr.Fail("Yönetici yetkisi gerekiyor. Komutu sudo ile çalıştır.")
	return exitFailed
}

func (a *app) enableTerminal(ctx context.Context, env *environment) int {
	if !a.terminal.isRoot {
		return a.needRoot()
	}
	user, problem := a.terminalUser(env.user)
	if problem != "" {
		a.stderr.Fail(problem)
		return exitFailed
	}
	if _, err := os.Stat(a.terminal.program); err != nil {
		a.stderr.Fail("Terminal programı bulunamadı: " + a.terminal.program + ". Yeni sürümü install.sh ile kur.")
		return exitFailed
	}
	token, err := env.store.Load()
	if errors.Is(err, tokenstore.ErrNoToken) {
		a.stderr.Fail("Ajan eşleştirilmemiş. Önce: sudo serverhelm-agent pair")
		return exitFailed
	}
	if err != nil {
		a.stderr.Fail("Anahtar okunamadı: " + env.store.Dir())
		return exitFailed
	}

	a.stdout.Println(
		"Telefonda terminal yetkisi olan kişi bu sunucuda her komutu çalıştırabilir.",
		"Linux kullanıcısı: "+user.Name,
	)
	if user.SudoWithoutPassword(a.terminal.root) {
		a.stdout.Println("! " + user.Name + " sudo'yu parola sormadan kullanabiliyor: terminali açan kişi doğrudan root olabilir.")
	} else {
		a.stdout.Println("sudo bu kullanıcının Linux parolasını sorar.")
	}
	for _, group := range user.Groups(a.terminal.root) {
		if !slices.Contains([]string{"docker", "lxd", "incus-admin"}, group) { // all can become root
			continue
		}
		a.stdout.Println("! " + user.Name + " " + group + " grubunda: sudo parolası olmadan da konteyner üzerinden root olunabilir.")
	}
	if !env.yes {
		if !a.terminal.canAsk {
			a.stderr.Fail("Onay sorulamıyor. Kabul ediyorsan komuta --yes ekle.")
			return exitFailed
		}
		switch yes, err := a.ask(ctx, "Terminal açılsın mı? [e/H] "); {
		case err != nil:
			a.stdout.Println("", "İptal edildi.")
			return exitInterrupted
		case !yes:
			a.stdout.Println("Terminal açılmadı.")
			return exitOK
		}
	}

	agent := env.client.Agent(token)
	key, err := agent.EnableTerminal(ctx)
	if err != nil {
		return a.terminalRequestFailed(env, err)
	}
	if err := a.installTerminal(ctx, user, key); err != nil {
		// Nothing half open: the key is useless, and the unit is gone.
		ctx := context.WithoutCancel(ctx)
		_ = agent.DisableTerminal(ctx)
		_ = a.terminal.units.Remove(ctx, terminalUnit)
		_ = os.RemoveAll(a.terminal.stateDir)
		a.stderr.Fail("Terminal açılamadı: " + err.Error())
		a.stderr.Println("Nedeni için: sudo journalctl -u serverhelm-terminal -n 20")
		return exitFailed
	}
	a.stdout.Success("Terminal açıldı. Telefonda sunucu sayfasından bağlanabilirsin.")
	a.stdout.Println("Kapatmak için: sudo serverhelm-agent terminal disable")
	return exitOK
}

// terminalUser returns the chosen user, or what is wrong with the choice.
func (a *app) terminalUser(name string) (account.User, string) {
	if name == "" {
		name, _ = a.lookupEnv("SUDO_USER")
	}
	if name == "" {
		return account.User{}, "Linux kullanıcısını belirt: sudo serverhelm-agent terminal enable --user AD"
	}
	shown := terminal.Printable(name)
	user, ok := account.Lookup(a.terminal.root, name)
	switch {
	case ok && user.UID == 0:
		return user, "Terminal root kullanıcısıyla açılmaz. Başka bir kullanıcı seç: --user AD"
	case !ok || !plainUserName.MatchString(name):
		return user, "Kullanıcı bulunamadı: " + shown
	case !user.CanLogIn():
		return user, "Bu kullanıcı oturum açamıyor: " + shown
	}
	return user, ""
}

func (a *app) installTerminal(ctx context.Context, user account.User, key api.Secret) error {
	// A new folder, because the old one may belong to another user.
	dir := a.terminal.stateDir
	if err := errors.Join(os.RemoveAll(dir), os.Mkdir(dir, 0o700)); err != nil {
		return err
	}
	if err := a.terminal.chown(dir, user.UID, user.GID); err != nil {
		return err
	}
	if err := tokenstore.NewTerminal(dir).Save(key); err != nil {
		return err
	}
	unit := strings.Replace(terminalUnitFile, "@USER@", user.Name, 1)
	return a.terminal.units.Install(ctx, terminalUnit, []byte(unit))
}

// removeTerminal closes the terminal on this machine, without the backend.
func (a *app) removeTerminal(ctx context.Context) int {
	err := errors.Join(a.terminal.units.Remove(ctx, terminalUnit), os.RemoveAll(a.terminal.stateDir))
	if err != nil {
		a.stderr.Fail("Terminal kapatılamadı: " + err.Error())
		return exitFailed
	}
	a.stdout.Success("Terminal kapatıldı.")
	return exitOK
}

func (a *app) revokeTerminal(ctx context.Context, env *environment) int {
	token, err := env.store.Load()
	if errors.Is(err, tokenstore.ErrNoToken) {
		return exitOK // no agent, no terminal key
	}
	if err == nil {
		err = env.client.Agent(token).DisableTerminal(ctx)
	}
	if err != nil && !api.IsRevoked(err) {
		a.stderr.Println("! Sunucuya ulaşılamadı; telefonda terminal bir süre daha görünebilir, bağlanılamaz.")
	}
	return exitOK
}

func (a *app) terminalRequestFailed(env *environment, err error) int {
	var apiErr *api.Error
	switch {
	case api.IsRevoked(err):
		a.stderr.Fail("Ajan anahtarı geçersiz. Yeniden eşleştir: sudo serverhelm-agent pair")
	case errors.As(err, &apiErr) && apiErr.Code == api.CodeNotFound, errors.As(err, &apiErr) && apiErr.Status == 405:
		a.stderr.Fail("Backend terminali desteklemiyor. Önce backend'i güncelle.")
	case errors.As(err, &apiErr) && apiErr.Message != "":
		a.stderr.Fail(terminal.Printable(apiErr.Message))
	default:
		a.stderr.Fail("Sunucuya ulaşılamadı: " + env.config.ServerURL)
	}
	return exitFailed
}

func (a *app) terminalStatus(ctx context.Context) int {
	unit, err := fs.ReadFile(a.terminal.root, "etc/systemd/system/"+terminalUnit)
	if errors.Is(err, fs.ErrNotExist) {
		a.statusLine("Terminal", "kapalı")
		return exitOK
	}
	if err != nil {
		a.stderr.Fail("Servis dosyası okunamadı: " + filepath.Base(terminalUnit))
		return exitFailed
	}
	user := "-"
	for line := range strings.Lines(string(unit)) {
		if name, ok := strings.CutPrefix(strings.TrimSpace(line), "User="); ok {
			user = terminal.Printable(name)
		}
	}
	a.statusLine("Terminal", "açık")
	a.statusLine("Linux kullanıcısı", user)
	active, err := a.terminal.units.Active(ctx, terminalUnit)
	if err != nil || !active {
		a.statusLine("Servis", "çalışmıyor")
		return exitFailed
	}
	a.statusLine("Servis", "çalışıyor")
	return exitOK
}

// ask returns false for anything but "e" and "evet".
func (a *app) ask(ctx context.Context, question string) (bool, error) {
	fmt.Fprint(a.stdout, question)
	answer := make(chan string, 1)
	go func() {
		// Reading cannot be canceled; on Ctrl+C the process ends anyway.
		line, _ := bufio.NewReader(a.stdin).ReadString('\n')
		answer <- strings.ToLower(strings.TrimSpace(line))
	}()
	select {
	case <-ctx.Done():
		return false, ctx.Err()
	case text := <-answer:
		return text == "e" || text == "evet", nil
	}
}
