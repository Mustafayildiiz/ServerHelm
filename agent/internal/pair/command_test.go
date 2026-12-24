package pair

import (
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/apitest"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/tokenstore"
)

const waiting = `Eşleştirme kodu isteniyor...
Kod hazır. Mobilde Sunucu ekle > Kamerayı aç'a dokun.

Kod:         K7F2-9QX2
Geçerlilik:  10 dakika, tek kullanımlık

Bekleniyor... İptal için Ctrl+C
`

const question = "Bu ajan zaten eşleştirilmiş. Yeniden eşleştirilsin mi? [e/H] "

type fixture struct {
	t       *testing.T
	ctx     context.Context
	cancel  context.CancelFunc
	backend *apitest.Backend
	clock   *clock.Fake
	store   *tokenstore.Store
	out     apitest.Output
	err     apitest.Output
	command Command
	done    chan int
}

func newFixture(t *testing.T) *fixture {
	t.Helper()
	f := &fixture{
		t:       t,
		backend: apitest.New(t),
		clock:   clock.NewFake(time.Date(2026, 1, 31, 14, 32, 0, 0, time.UTC)),
		store:   tokenstore.New(t.TempDir()),
		done:    make(chan int, 1),
	}
	f.ctx, f.cancel = context.WithTimeout(context.Background(), 30*time.Second)
	t.Cleanup(f.cancel)

	client, err := api.New(f.backend.URL(), "test")
	if err != nil {
		t.Fatal(err)
	}
	f.command = Command{
		Flow:      Flow{Client: client, Clock: f.clock},
		Store:     f.store,
		Info:      api.PairStartRequest{Version: "test", OSInfo: "Ubuntu 24.04"},
		ServerURL: f.backend.URL(),
		In:        strings.NewReader(""),
		Out:       terminal.Stream{Writer: &f.out},
		Err:       terminal.Stream{Writer: &f.err},
	}
	return f
}

func (f *fixture) start() {
	go func() { f.done <- f.command.Run(f.ctx) }()
}

func (f *fixture) finish(wantCode int, wantOut, wantErr string) {
	f.t.Helper()
	if code := <-f.done; code != wantCode {
		f.t.Errorf("exit code = %d, want %d", code, wantCode)
	}
	if got := f.out.String(); got != wantOut {
		f.t.Errorf("stdout:\n%s\nwant:\n%s", got, wantOut)
	}
	if got := f.err.String(); got != wantErr {
		f.t.Errorf("stderr:\n%s\nwant:\n%s", got, wantErr)
	}
	for _, secret := range f.backend.Secrets() {
		if strings.Contains(f.out.String()+f.err.String(), secret) {
			f.t.Error("a credential was printed")
		}
	}
}

func (f *fixture) advance(d time.Duration) {
	f.t.Helper()
	if err := f.clock.BlockUntil(f.ctx, 1); err != nil {
		f.t.Fatalf("pair does not wait: %v", err)
	}
	f.clock.Advance(d)
}

func (f *fixture) wantToken(want api.Secret) {
	f.t.Helper()
	got, err := f.store.Load()
	if want == "" {
		if !errors.Is(err, tokenstore.ErrNoToken) {
			f.t.Errorf("a token was saved (err = %v)", err)
		}
		return
	}
	if err != nil || got != want {
		f.t.Errorf("saved token is not the expected one (err = %v)", err)
	}
}

func TestPairApproved(t *testing.T) {
	f := newFixture(t)
	f.start()
	code := f.backend.NextCode()
	f.backend.Answer(code, "pending")
	f.advance(time.Second)
	f.backend.Answer(code, "approved")

	f.finish(0, waiting+`
✓ Eşleştirildi: Ev Sunucusu

Ajan servisi birkaç saniye içinde bağlanır.
Durumu görmek için:
  sudo systemctl status serverhelm-agent
`, "")
	f.wantToken("shagt_test-1")
}

func TestPairExpired(t *testing.T) {
	f := newFixture(t)
	f.start()
	f.backend.Answer(f.backend.NextCode(), "expired")

	f.finish(1, waiting, `
✗ Kodun süresi doldu: 10 dakika içinde eşleştirilmedi.

Yeni kod için komutu tekrar çalıştır:
  sudo serverhelm-agent pair
`)
	f.wantToken("")
}

// The agent does not wait forever for a backend that never says "expired".
func TestPairExpiresLocally(t *testing.T) {
	f := newFixture(t)
	f.start()
	code := f.backend.NextCode()
	f.backend.Answer(code, "pending")
	f.advance(codeLifetime + expiryGrace + time.Second)
	f.backend.Answer(code, "pending")

	if got := <-f.done; got != 1 {
		t.Errorf("exit code = %d, want 1", got)
	}
	f.err.WaitFor(t, "✗ Kodun süresi doldu", 1)
}

func TestPairUnreachable(t *testing.T) {
	f := newFixture(t)
	f.backend.Stop()
	f.start()
	f.finish(1, "Eşleştirme kodu isteniyor...\n", "✗ Sunucuya ulaşılamadı: "+f.backend.URL()+"\n")
}

func TestPairSurvivesOutageWhileWaiting(t *testing.T) {
	f := newFixture(t)
	f.start()
	code := f.backend.NextCode()
	f.out.WaitFor(t, "Bekleniyor...", 1)
	f.backend.Stop()
	f.advance(2 * time.Second)
	if err := f.clock.BlockUntil(f.ctx, 1); err != nil {
		t.Fatal(err)
	}
	f.backend.Start()
	f.clock.Advance(4 * time.Second)
	f.backend.Answer(code, "approved")

	f.out.WaitFor(t, "✓ Eşleştirildi: Ev Sunucusu", 1)
	if got := <-f.done; got != 0 {
		t.Errorf("exit code = %d, want 0", got)
	}
	f.wantToken("shagt_test-1")
}

func TestPairUnreachableUntilDeadline(t *testing.T) {
	f := newFixture(t)
	f.start()
	f.backend.NextCode()
	f.out.WaitFor(t, "Bekleniyor...", 1)
	f.backend.Stop()
	f.advance(codeLifetime + time.Second)
	f.finish(1, waiting, "✗ Sunucuya ulaşılamadı: "+f.backend.URL()+"\n")
}

func TestPairAPIErrorShowsMessage(t *testing.T) {
	f := newFixture(t)
	f.backend.RejectPairing("rate_limited", "Çok fazla deneme yaptın. Biraz sonra yeniden dene.")
	f.start()
	f.finish(1, "Eşleştirme kodu isteniyor...\n", "✗ Çok fazla deneme yaptın. Biraz sonra yeniden dene.\n")
}

// The token is delivered once. If that response is lost the backend answers
// 401 from then on.
func TestPairTokenLost(t *testing.T) {
	f := newFixture(t)
	f.start()
	f.backend.Answer(f.backend.NextCode(), "lost")
	f.advance(2 * time.Second)
	f.finish(1, waiting, `
✗ Eşleştirme onaylandı ama anahtar alınamadı.

Mobilde ajan anahtarını iptal et, sonra komutu tekrar çalıştır:
  sudo serverhelm-agent pair
`)
	f.wantToken("")
}

func TestPairCanceled(t *testing.T) {
	f := newFixture(t)
	f.start()
	f.backend.NextCode()
	f.out.WaitFor(t, "Bekleniyor...", 1)
	f.cancel()
	f.finish(130, waiting, "İptal edildi.\n")
	f.wantToken("")
}

func TestPairAlreadyPaired(t *testing.T) {
	const oldToken, newToken = "shagt_old", "shagt_test-1"
	tests := []struct {
		name, answer string
		force        bool
		prompt       string
		want         api.Secret
	}{
		{"default is no", "\n", false, question, oldToken},
		{"end of input is no", "", false, question, oldToken},
		{"no", "h\n", false, question, oldToken},
		{"yes", "e\n", false, question, newToken},
		{"capital yes", "E\r\n", false, question, newToken},
		{"force does not ask", "", true, "", newToken},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := newFixture(t)
			if err := f.store.Save(oldToken); err != nil {
				t.Fatal(err)
			}
			f.command.In = strings.NewReader(tt.answer)
			f.command.Force = tt.force
			f.start()
			if tt.want == newToken {
				f.backend.Answer(f.backend.NextCode(), "approved")
			}
			if code := <-f.done; code != 0 {
				t.Errorf("exit code = %d, want 0", code)
			}
			if got := f.out.String(); strings.Contains(got, question) != (tt.prompt != "") {
				t.Errorf("unexpected prompt in %q", got)
			}
			f.wantToken(tt.want)
		})
	}
}

func TestPairCanceledAtPrompt(t *testing.T) {
	f := newFixture(t)
	if err := f.store.Save("shagt_old"); err != nil {
		t.Fatal(err)
	}
	stdin, stdinWriter := io.Pipe()
	defer stdinWriter.Close()
	f.command.In = stdin
	f.start()
	f.out.WaitFor(t, question, 1)
	f.cancel()
	f.finish(130, question, "İptal edildi.\n")
	f.wantToken("shagt_old")
}

// A code must not be requested when the token could not be saved.
func TestPairNotWritable(t *testing.T) {
	f := newFixture(t)
	missing := filepath.Join(t.TempDir(), "missing")
	f.command.Store = tokenstore.New(missing)
	f.start()
	f.finish(1, "", "✗ Anahtar yazılamadı: "+missing+". Komutu sudo ile çalıştır.\n")
	if n := f.backend.Requests(); n != 0 {
		t.Errorf("%d requests were sent, want none", n)
	}
}

func TestPairWriteFailsAfterApproval(t *testing.T) {
	f := newFixture(t)
	f.start()
	code := f.backend.NextCode()
	if err := os.RemoveAll(f.store.Dir()); err != nil {
		t.Fatal(err)
	}
	f.backend.Answer(code, "approved")
	f.finish(1, waiting, "✗ Anahtar yazılamadı: "+f.store.Dir()+". Komutu sudo ile çalıştır.\n")
}

func TestShowCodeOnTerminal(t *testing.T) {
	var out strings.Builder
	ShowCode(terminal.Stream{Writer: &out, IsTerminal: true}, "K7F2-9QXM")
	for _, want := range []string{"█", qrColors, "\x1b[94mKod:         K7F2-9QXM\x1b[0m\n"} {
		if !strings.Contains(out.String(), want) {
			t.Errorf("output lacks %q", want)
		}
	}
}

func TestQRCode(t *testing.T) {
	if got, want := link("K7F2-9QXM"), "serverhelm://pair?code=K7F29QXM"; got != want {
		t.Errorf("link = %q, want %q", got, want)
	}
	image, err := renderQR(link("K7F2-9QXM"))
	if err != nil {
		t.Fatal(err)
	}
	rows := strings.Split(strings.TrimSuffix(image, "\n"), "\n")
	// Version 2 has 25 modules; with the border that is 29 columns.
	if len(rows) != 15 {
		t.Errorf("%d rows, want 15", len(rows))
	}
	for i, row := range rows {
		row = strings.TrimSuffix(strings.TrimPrefix(row, qrColors), qrReset)
		if n := len([]rune(row)); n != 29 {
			t.Errorf("row %d has %d columns, want 29", i, n)
		}
		if !strings.HasPrefix(row, "██") || !strings.HasSuffix(row, "██") {
			t.Errorf("row %d has no white border", i)
		}
	}
	// Top edge of the upper left finder pattern: seven black modules above
	// black, white, white, white, white, white, black.
	if row := strings.TrimPrefix(rows[1], qrColors); !strings.HasPrefix(row, "██ ▄▄▄▄▄ █") {
		t.Errorf("finder pattern is not where it should be: %q", row)
	}
}
