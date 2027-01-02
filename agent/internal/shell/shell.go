//go:build linux

// Package shell starts the login shell of the current user on a pseudo terminal. Only
// serverhelm-terminal may use it, never the agent (internal/policy).
package shell

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/creack/pty"
	"golang.org/x/sys/unix"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/account"
	"github.com/Mustafayildiiz/ServerHelm/agent/internal/clock"
)

const (
	hangupTime = 5 * time.Second
	checkEvery = 50 * time.Millisecond
	// lastOutput is how long to wait for more output when a process of another user, such
	// as one behind sudo, still has the terminal open after the shell ended.
	lastOutput = time.Second
	// inputTime is less than the 60 seconds after which the backend misses the answer to
	// a ping: nothing is read from the connection while the shell takes no input.
	inputTime = 45 * time.Second
)

// Shell is a login shell. It implements remote.Shell.
type Shell struct {
	clk    clock.Clock
	pty    *os.File
	pid    int
	exited chan struct{} // the shell itself
	over   chan struct{} // the shell and everything in its session
	end    func()
}

// Open starts the shell of user, who must be the user of this process. lang is the
// language of the system.
func Open(clk clock.Clock, user account.User, lang string, cols, rows int) (*Shell, error) {
	cmd := &exec.Cmd{
		Path: user.Shell,
		Args: []string{"-" + filepath.Base(user.Shell)}, // the sign of a login shell
		Env:  environment(user, lang),
		Dir:  user.Home,
	}
	if info, err := os.Stat(user.Home); err != nil || !info.IsDir() {
		cmd.Dir = "/"
	}
	f, err := start(cmd, cols, rows)
	if err != nil {
		return nil, fmt.Errorf("start shell: %w", err)
	}
	s := &Shell{clk: clk, pty: f, pid: cmd.Process.Pid, exited: make(chan struct{}), over: make(chan struct{})}
	s.end = sync.OnceFunc(s.endSession)
	go func() {
		_ = cmd.Wait()
		close(s.exited)
		s.end()
	}()
	return s, nil
}

// start runs cmd on a new pseudo terminal, in a session of its own.
func start(cmd *exec.Cmd, cols, rows int) (_ *os.File, err error) {
	f, tty, err := pty.Open()
	if err != nil {
		return nil, err
	}
	defer func() {
		_ = tty.Close()
		if err != nil {
			_ = f.Close()
		}
	}()
	if err := pty.Setsize(f, size(cols, rows)); err != nil {
		return nil, err
	}
	// As SSH does: without it, deleting takes only half of a letter such as "ş". Before the
	// shell starts, since it keeps the settings it finds.
	settings, err := unix.IoctlGetTermios(int(tty.Fd()), unix.TCGETS)
	if err != nil {
		return nil, err
	}
	settings.Iflag |= unix.IUTF8
	if err := unix.IoctlSetTermios(int(tty.Fd()), unix.TCSETS, settings); err != nil {
		return nil, err
	}
	cmd.Stdin, cmd.Stdout, cmd.Stderr = tty, tty, tty
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true, Setctty: true}
	return f, cmd.Start()
}

// environment is complete: nothing of the service gets into the shell.
func environment(user account.User, lang string) []string {
	if upper := strings.ToUpper(lang); !strings.HasSuffix(upper, "UTF-8") && !strings.HasSuffix(upper, "UTF8") {
		lang = "C.UTF-8"
	}
	return []string{
		"HOME=" + user.Home, "USER=" + user.Name, "LOGNAME=" + user.Name, "SHELL=" + user.Shell,
		"PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
		"TERM=xterm-256color", "LANG=" + lang,
	}
}

func size(cols, rows int) *pty.Winsize {
	return &pty.Winsize{Cols: uint16(cols), Rows: uint16(rows)}
}

func (s *Shell) Read(p []byte) (int, error) {
	for {
		ended := false
		select {
		case <-s.over:
			ended = true
			_ = s.pty.SetReadDeadline(s.clk.Now().Add(lastOutput))
		default:
		}
		n, err := s.pty.Read(p)
		switch {
		case n > 0:
			return n, nil
		case !ended && errors.Is(err, os.ErrDeadlineExceeded):
			// endSession woke this read up.
		case err != nil: // EIO once nobody has the terminal open
			return 0, io.EOF
		}
	}
}

func (s *Shell) Write(p []byte) (int, error) {
	_ = s.pty.SetWriteDeadline(s.clk.Now().Add(inputTime))
	n, err := s.pty.Write(p)
	select {
	case <-s.exited:
		if err != nil {
			err = io.EOF
		}
	default:
	}
	return n, err
}

// Resize changes the size of the terminal.
func (s *Shell) Resize(cols, rows int) error {
	return pty.Setsize(s.pty, size(cols, rows))
}

// Close ends the shell and everything in its session.
func (s *Shell) Close() {
	// The kernel then sends SIGHUP, also to programs that run as root behind sudo.
	_ = s.pty.Close()
	s.end()
	<-s.exited
}

// endSession asks every process of the session to end, and kills those that do not. A
// program such as tmux leaves the session on purpose and stays.
func (s *Shell) endSession() {
	defer func() {
		close(s.over)
		_ = s.pty.SetReadDeadline(s.clk.Now())
	}()
	s.signal(syscall.SIGHUP)
	for end := s.clk.Now().Add(hangupTime); s.clk.Now().Before(end); {
		if len(s.processes()) == 0 {
			return
		}
		<-s.clk.NewTimer(checkEvery).C
	}
	s.signal(syscall.SIGKILL)
}

func (s *Shell) signal(sig syscall.Signal) {
	for _, pid := range s.processes() {
		_ = syscall.Kill(pid, sig) // fails for other users
	}
}

// processes lists the session. A shell gives every job a process group of its own, so the
// group of the shell is not enough.
func (s *Shell) processes() []int {
	dirs, _ := fs.Glob(os.DirFS("/proc"), "[0-9]*")
	var pids []int
	for _, dir := range dirs {
		stat, err := os.ReadFile("/proc/" + dir + "/stat")
		if err != nil {
			continue
		}
		// pid (name) state ppid pgrp session …; the name may contain anything.
		fields := strings.Fields(string(stat[bytes.LastIndexByte(stat, ')')+1:]))
		if len(fields) < 4 || fields[0] == "Z" || fields[3] != strconv.Itoa(s.pid) {
			continue
		}
		if pid, err := strconv.Atoi(dir); err == nil {
			pids = append(pids, pid)
		}
	}
	return pids
}
