package pair

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

// Exit codes of the pair command.
const (
	exitOK       = 0
	exitFailed   = 1
	exitCanceled = 130
)

const pairCommand = "  sudo serverhelm-agent pair"

// Command is the interactive "serverhelm-agent pair". Its texts and exit codes
// are defined in docs/18-metinler.md.
type Command struct {
	Flow      Flow
	Store     *tokenstore.Store
	Info      api.PairStartRequest
	ServerURL string
	// Force skips the question when the agent is already paired.
	Force bool

	In  io.Reader
	Out terminal.Stream
	Err terminal.Stream
}

// Run pairs the agent, saves the token and returns the exit code.
func (c *Command) Run(ctx context.Context) int {
	// The token is sent only once, so everything that could keep it from being
	// saved is checked first.
	if c.Store.CheckWritable() != nil {
		return c.notWritable()
	}
	if !c.Force {
		proceed, err := c.confirm(ctx)
		if err != nil {
			return c.canceled()
		}
		if !proceed {
			return exitOK
		}
	}

	c.Out.Println("Eşleştirme kodu isteniyor...")
	result, err := c.Flow.Run(ctx, c.Info, func(code string) { ShowCode(c.Out, code) })
	if err != nil {
		if ctx.Err() != nil {
			return c.canceled()
		}
		c.explain(err)
		return exitFailed
	}
	// From here on Ctrl+C is ignored: the token must reach the disk.
	if c.Store.Save(result.Token) != nil {
		return c.notWritable()
	}

	c.Out.Println("")
	c.Out.Success("Eşleştirildi: " + terminal.Printable(result.ServerName))
	c.Out.Println(
		"",
		"Ajan servisi birkaç saniye içinde bağlanır.",
		"Durumu görmek için:",
		"  sudo systemctl status serverhelm-agent",
	)
	return exitOK
}

// confirm asks before an existing token is replaced. Only "e" and "evet" mean
// yes; the end of the input means no.
func (c *Command) confirm(ctx context.Context) (bool, error) {
	if _, err := c.Store.Load(); errors.Is(err, tokenstore.ErrNoToken) {
		return true, nil
	}
	fmt.Fprint(c.Out, "Bu ajan zaten eşleştirilmiş. Yeniden eşleştirilsin mi? [e/H] ")

	answer := make(chan string, 1)
	go func() {
		// Reading cannot be canceled; on Ctrl+C the process ends anyway.
		line, _ := bufio.NewReader(c.In).ReadString('\n')
		answer <- strings.ToLower(strings.TrimSpace(line))
	}()
	select {
	case <-ctx.Done():
		return false, ctx.Err()
	case a := <-answer:
		return a == "e" || a == "evet", nil
	}
}

func (c *Command) explain(err error) {
	var apiErr *api.Error
	switch {
	case errors.Is(err, ErrExpired):
		c.Err.Println("")
		c.Err.Fail("Kodun süresi doldu: 10 dakika içinde eşleştirilmedi.")
		c.Err.Println("", "Yeni kod için komutu tekrar çalıştır:", pairCommand)
	case errors.Is(err, ErrTokenLost):
		c.Err.Println("")
		c.Err.Fail("Eşleştirme onaylandı ama anahtar alınamadı.")
		c.Err.Println("", "Mobilde ajan anahtarını iptal et, sonra komutu tekrar çalıştır:", pairCommand)
	case errors.As(err, &apiErr) && apiErr.Message != "" && apiErr.Status < http.StatusInternalServerError:
		// For example 429: the API message is meant for the user.
		c.Err.Fail(terminal.Printable(apiErr.Message))
	default:
		c.Err.Fail("Sunucuya ulaşılamadı: " + c.ServerURL)
	}
}

func (c *Command) notWritable() int {
	c.Err.Fail(fmt.Sprintf("Anahtar yazılamadı: %s. Komutu sudo ile çalıştır.", c.Store.Dir()))
	return exitFailed
}

func (c *Command) canceled() int {
	if c.Err.IsTerminal {
		// The terminal has just echoed "^C".
		c.Err.Println("")
	}
	c.Err.Println("İptal edildi.")
	return exitCanceled
}
