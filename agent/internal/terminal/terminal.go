// Package terminal writes the user-visible output of the commands.
package terminal

import (
	"fmt"
	"io"
	"os"
	"strings"
	"unicode"
)

// Colors of docs/18-metinler.md: success green, error red, code blue.
const (
	green = "\x1b[32m"
	red   = "\x1b[31m"
	blue  = "\x1b[94m"
	reset = "\x1b[0m"
)

// Stream is a terminal or a redirected output. Colors are written only to a
// terminal.
type Stream struct {
	io.Writer
	IsTerminal bool
}

// NewStream returns a stream for a standard output of the process.
func NewStream(f *os.File) Stream {
	info, err := f.Stat()
	return Stream{Writer: f, IsTerminal: err == nil && info.Mode()&os.ModeCharDevice != 0}
}

// Println writes each argument on its own line.
func (s Stream) Println(lines ...string) {
	for _, line := range lines {
		fmt.Fprintln(s, line)
	}
}

// Success writes a line that begins with a green check mark.
func (s Stream) Success(text string) {
	s.paint(green, "✓ "+text)
}

// Fail writes a line that begins with a red cross.
func (s Stream) Fail(text string) {
	s.paint(red, "✗ "+text)
}

// Highlight writes a blue line.
func (s Stream) Highlight(text string) {
	s.paint(blue, text)
}

func (s Stream) paint(color, text string) {
	if s.IsTerminal {
		text = color + text + reset
	}
	s.Println(text)
}

// Printable removes control characters from text that comes from outside, which
// could otherwise send escape sequences to the terminal.
func Printable(text string) string {
	return strings.Map(func(r rune) rune {
		if unicode.IsControl(r) {
			return -1
		}
		return r
	}, text)
}
