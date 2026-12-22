package mail

import (
	"bufio"
	"context"
	"errors"
	"io"
	"mime"
	"mime/multipart"
	"net"
	netmail "net/mail"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

func TestVerificationCodeTemplate(t *testing.T) {
	msg, err := VerificationCode("a@b.test", "482915")
	if err != nil {
		t.Fatal(err)
	}
	if msg.Subject != "ServerHelm doğrulama kodun" {
		t.Errorf("subject = %q", msg.Subject)
	}
	for name, body := range map[string]string{"html": msg.HTML, "text": msg.Text} {
		for _, want := range []string{
			"E-postanı doğrula",
			"ServerHelm hesabını oluşturmayı tamamlamak için uygulamadaki kod alanına aşağıdaki 6 haneli kodu gir. Kod 15 dakika geçerlidir.",
			"482 915",
			"Bu kodu kimseyle paylaşma.",
			"Bu hesabı sen oluşturmadıysan e-postayı yok sayabilirsin.",
			"ServerHelm · Sunucularını mobilden izle, yetkiyle paylaş.",
		} {
			if !strings.Contains(body, want) {
				t.Errorf("%s body misses %q", name, want)
			}
		}
	}
	if strings.Contains(msg.HTML, "<img") {
		t.Error("e-mail must not contain images")
	}
}

func TestPasswordResetTemplate(t *testing.T) {
	const link = "https://host.test/sifirla/abc_DEF-123"
	msg, err := PasswordReset("a@b.test", link)
	if err != nil {
		t.Fatal(err)
	}
	if msg.Subject != "ServerHelm parolanı sıfırla" {
		t.Errorf("subject = %q", msg.Subject)
	}
	for _, want := range []string{
		"Bağlantı 30 dakika geçerlidir ve yalnızca bir kez kullanılabilir.",
		`href="` + link + `"`,
		"Düğme çalışmıyorsa bu bağlantıyı telefonunda aç:",
		"Bu isteği sen yapmadıysan e-postayı yok sayabilirsin; parolan değişmez.",
	} {
		if !strings.Contains(msg.HTML, want) {
			t.Errorf("html misses %q", want)
		}
	}
	if !strings.Contains(msg.Text, link) {
		t.Error("text misses the link")
	}
}

type fakeSender struct {
	fail  int
	calls int
}

func (f *fakeSender) Send(ctx context.Context, _ Message) error {
	f.calls++
	if _, ok := ctx.Deadline(); !ok {
		return errors.New("attempt has no deadline")
	}
	if f.calls <= f.fail {
		return errors.New("temporary failure")
	}
	return nil
}

func TestRetrier(t *testing.T) {
	tests := []struct {
		name      string
		fail      int
		wantCalls int
		wantErr   bool
	}{
		{"first try", 0, 1, false},
		{"third try", 2, 3, false},
		{"gives up", 5, 3, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			s := &fakeSender{fail: tt.fail}
			r := NewRetrier(s)
			r.Backoff = 0
			err := r.Send(context.Background(), Message{})
			if (err != nil) != tt.wantErr || s.calls != tt.wantCalls {
				t.Errorf("err = %v, calls = %d", err, s.calls)
			}
		})
	}
	if SendTimeout != 10*time.Second {
		t.Errorf("SendTimeout = %v", SendTimeout)
	}
}

// startSMTP runs a one-connection SMTP server and returns its port and the
// captured envelope and message.
func startSMTP(t *testing.T) (int, <-chan []string) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = ln.Close() })
	out := make(chan []string, 1)
	go func() {
		conn, err := ln.Accept()
		if err != nil {
			return
		}
		defer conn.Close()
		r := bufio.NewReader(conn)
		reply := func(s string) { _, _ = io.WriteString(conn, s+"\r\n") }
		reply("220 test")
		var from, to string
		var data strings.Builder
		for {
			line, err := r.ReadString('\n')
			if err != nil {
				return
			}
			switch cmd := strings.TrimSpace(line); {
			case strings.HasPrefix(cmd, "MAIL FROM:"):
				from = cmd
				reply("250 ok")
			case strings.HasPrefix(cmd, "RCPT TO:"):
				to = cmd
				reply("250 ok")
			case cmd == "DATA":
				reply("354 go")
				for {
					l, err := r.ReadString('\n')
					if err != nil {
						return
					}
					if l == ".\r\n" {
						break
					}
					data.WriteString(l)
				}
				reply("250 queued")
				out <- []string{from, to, data.String()}
				return // drop the connection: QUIT fails, delivery must still succeed
			default:
				reply("250 ok")
			}
		}
	}()
	return ln.Addr().(*net.TCPAddr).Port, out
}

func TestSMTPSender(t *testing.T) {
	port, got := startSMTP(t)
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	s, err := NewSMTPSender(SMTPConfig{Host: "127.0.0.1", Port: port, From: "ServerHelm <no-reply@serverhelm.test>"}, clk)
	if err != nil {
		t.Fatal(err)
	}
	msg, _ := VerificationCode("user@serverhelm.test", "482915")
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := s.Send(ctx, msg); err != nil {
		t.Fatalf("Send: %v", err)
	}
	r := <-got
	if !strings.HasPrefix(r[0], "MAIL FROM:<no-reply@serverhelm.test>") || !strings.HasPrefix(r[1], "RCPT TO:<user@serverhelm.test>") {
		t.Errorf("envelope = %q %q", r[0], r[1])
	}
	parsed, err := netmail.ReadMessage(strings.NewReader(r[2]))
	if err != nil {
		t.Fatal(err)
	}
	subject, err := new(mime.WordDecoder).DecodeHeader(parsed.Header.Get("Subject"))
	if err != nil || subject != msg.Subject {
		t.Errorf("subject = %q, %v", subject, err)
	}
	_, params, err := mime.ParseMediaType(parsed.Header.Get("Content-Type"))
	if err != nil {
		t.Fatal(err)
	}
	mr := multipart.NewReader(parsed.Body, params["boundary"])
	for _, want := range []string{msg.Text, msg.HTML} {
		p, err := mr.NextPart() // decodes quoted-printable
		if err != nil {
			t.Fatal(err)
		}
		body, _ := io.ReadAll(p)
		if strings.ReplaceAll(string(body), "\r\n", "\n") != strings.ReplaceAll(want, "\r\n", "\n") {
			t.Errorf("part %q does not round-trip", p.Header.Get("Content-Type"))
		}
	}
}

func TestSMTPSenderHonorsContext(t *testing.T) {
	// The server accepts the connection but never greets.
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer ln.Close()
	s, err := NewSMTPSender(SMTPConfig{Host: "127.0.0.1", Port: ln.Addr().(*net.TCPAddr).Port, From: "a@b.test"}, clock.System{})
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 50*time.Millisecond)
	defer cancel()
	if err := s.Send(ctx, Message{To: "c@d.test"}); !errors.Is(err, context.DeadlineExceeded) {
		t.Errorf("err = %v, want DeadlineExceeded", err)
	}
}

func TestNewSMTPSenderValidates(t *testing.T) {
	for _, cfg := range []SMTPConfig{{From: "a@b.test"}, {Host: "h"}, {Host: "h", From: "not an address"}} {
		if _, err := NewSMTPSender(cfg, clock.System{}); err == nil {
			t.Errorf("%+v accepted", cfg)
		}
	}
}
