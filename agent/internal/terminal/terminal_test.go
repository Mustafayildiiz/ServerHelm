package terminal

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestColorsOnlyOnTerminal(t *testing.T) {
	write := func(isTerminal bool) string {
		var b strings.Builder
		s := Stream{Writer: &b, IsTerminal: isTerminal}
		s.Println("bir", "iki")
		s.Success("tamam")
		s.Fail("hata")
		s.Highlight("kod")
		return b.String()
	}
	if got, want := write(false), "bir\niki\n✓ tamam\n✗ hata\nkod\n"; got != want {
		t.Errorf("redirected output = %q, want %q", got, want)
	}
	want := "bir\niki\n\x1b[32m✓ tamam\x1b[0m\n\x1b[31m✗ hata\x1b[0m\n\x1b[94mkod\x1b[0m\n"
	if got := write(true); got != want {
		t.Errorf("terminal output = %q, want %q", got, want)
	}
}

func TestFileIsNotATerminal(t *testing.T) {
	f, err := os.Create(filepath.Join(t.TempDir(), "out"))
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	if NewStream(f).IsTerminal {
		t.Error("a regular file was taken for a terminal")
	}
}

func TestPrintable(t *testing.T) {
	if got, want := Printable("Ev\x1b[2J Sunucusu\r\n ç"), "Ev[2J Sunucusu ç"; got != want {
		t.Errorf("Printable = %q, want %q", got, want)
	}
}
