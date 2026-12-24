package pair

import (
	"net/url"
	"strings"

	"rsc.io/qr"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/terminal"
)

const (
	// White on black from the fixed 256-color cube, so that the QR code does
	// not depend on the theme of the terminal.
	qrColors = "\x1b[38;5;231;48;5;16m"
	qrReset  = "\x1b[0m"

	// quietZone is the white border around the QR code, in modules.
	quietZone = 2
)

// ShowCode tells the user how to approve the pairing. The QR code is drawn only
// on a terminal.
func ShowCode(out terminal.Stream, code string) {
	out.Println("Kod hazır. Mobilde Sunucu ekle > Kamerayı aç'a dokun.", "")
	if out.IsTerminal {
		if image, err := renderQR(link(code)); err == nil {
			out.Println(image)
		}
	}
	out.Highlight("Kod:         " + terminal.Printable(code))
	out.Println(
		"Geçerlilik:  10 dakika, tek kullanımlık",
		"",
		"Bekleniyor... İptal için Ctrl+C",
	)
}

// link is the content that the mobile app accepts in a QR code.
func link(code string) string {
	return "serverhelm://pair?code=" + url.QueryEscape(strings.ReplaceAll(code, "-", ""))
}

// renderQR draws content with one character per two modules, one above the
// other.
func renderQR(content string) (string, error) {
	image, err := qr.Encode(content, qr.L)
	if err != nil {
		return "", err
	}

	blocks := map[[2]bool]rune{ // {upper module is black, lower module is black}
		{true, true}:   ' ',
		{true, false}:  '▄',
		{false, true}:  '▀',
		{false, false}: '█',
	}
	var b strings.Builder
	for y := -quietZone; y < image.Size+quietZone; y += 2 {
		b.WriteString(qrColors)
		for x := -quietZone; x < image.Size+quietZone; x++ {
			b.WriteRune(blocks[[2]bool{image.Black(x, y), image.Black(x, y+1)}])
		}
		b.WriteString(qrReset + "\n")
	}
	return b.String(), nil
}
