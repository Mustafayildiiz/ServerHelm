package main

import (
	"errors"
	"io"
	"testing"
)

func TestEcho(t *testing.T) {
	t.Parallel()
	e := newEcho(80, 24)
	if _, err := e.Write([]byte("ls\r\x04more")); !errors.Is(err, io.EOF) {
		t.Errorf("end of input = %v", err)
	}
	out, err := io.ReadAll(e)
	want := "\x1b[32mSimülatör terminali\x1b[0m: yazdığın geri yazılır, Ctrl+D kapatır.\r\n[80×24]\r\n$ ls\r\n$ "
	if err != nil || string(out) != want {
		t.Errorf("output = %q, %v", out, err)
	}
}
