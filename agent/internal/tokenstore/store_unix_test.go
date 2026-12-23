//go:build unix

package tokenstore

import (
	"errors"
	"os"
	"path/filepath"
	"syscall"
	"testing"
)

func TestTokenFileMode(t *testing.T) {
	// The mode must not depend on the umask of the caller.
	old := syscall.Umask(0)
	defer syscall.Umask(old)

	store := New(t.TempDir())
	for range 2 {
		if err := store.Save("shagt_mode"); err != nil {
			t.Fatal(err)
		}
		info, err := os.Stat(filepath.Join(store.Dir(), fileName))
		if err != nil {
			t.Fatal(err)
		}
		if got := info.Mode().Perm(); got != 0o600 {
			t.Errorf("mode = %o, want 600", got)
		}
	}
}

// Without root the ownership change cannot really happen, so this test checks
// when it is requested and with which owner.
func TestOwnerFollowsStateDirWhenRoot(t *testing.T) {
	dir := t.TempDir()
	wantUID, wantGID, err := dirOwner(dir)
	if err != nil {
		t.Fatal(err)
	}

	for _, euid := range []int{0, 1000} {
		store := New(dir)
		store.euid = func() int { return euid }
		calls := 0
		store.chown = func(f *os.File, uid, gid int) error {
			calls++
			if uid != wantUID || gid != wantGID {
				t.Errorf("chown to %d:%d, want %d:%d", uid, gid, wantUID, wantGID)
			}
			if filepath.Base(f.Name()) == fileName {
				t.Error("owner changed after the file became visible")
			}
			return nil
		}
		if err := store.Save("shagt_owner"); err != nil {
			t.Fatal(err)
		}
		if want := map[int]int{0: 1, 1000: 0}[euid]; calls != want {
			t.Errorf("euid %d: %d chown calls, want %d", euid, calls, want)
		}
	}
}

func TestFailedOwnerChangeKeepsOldToken(t *testing.T) {
	store := New(t.TempDir())
	if err := store.Save("shagt_old"); err != nil {
		t.Fatal(err)
	}
	store.euid = func() int { return 0 }
	store.chown = func(*os.File, int, int) error { return errors.New("denied") }

	if err := store.Save("shagt_new"); err == nil {
		t.Fatal("Save succeeded although the owner could not be set")
	}
	if got, err := store.Load(); err != nil || got != "shagt_old" {
		t.Errorf("old token was not kept: err = %v", err)
	}
	assertOnlyTokenFile(t, store.Dir())
}

// Runs only as root, for example in a container.
func TestRealOwnerChange(t *testing.T) {
	if os.Geteuid() != 0 {
		t.Skip("needs root")
	}
	const uid, gid = 12345, 23456
	dir := t.TempDir()
	if err := os.Chown(dir, uid, gid); err != nil {
		t.Fatal(err)
	}
	if err := New(dir).Save("shagt_root"); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(filepath.Join(dir, fileName))
	if err != nil {
		t.Fatal(err)
	}
	stat := info.Sys().(*syscall.Stat_t)
	if stat.Uid != uid || stat.Gid != gid || info.Mode().Perm() != 0o600 {
		t.Errorf("owner %d:%d mode %o, want %d:%d mode 600", stat.Uid, stat.Gid, info.Mode().Perm(), uid, gid)
	}
}

func TestLoadPermissionDeniedIsNotMissing(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root can read every file")
	}
	store := New(t.TempDir())
	if err := store.Save("shagt_locked"); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(filepath.Join(store.Dir(), fileName), 0); err != nil {
		t.Fatal(err)
	}
	if _, err := store.Load(); err == nil || errors.Is(err, ErrNoToken) {
		t.Errorf("Load = %v, want a permission error", err)
	}
}
