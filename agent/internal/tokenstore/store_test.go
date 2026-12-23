package tokenstore

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

func assertOnlyTokenFile(t *testing.T, dir string) {
	t.Helper()
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	for _, e := range entries {
		if e.Name() != fileName {
			t.Errorf("unexpected file left in state directory: %s", e.Name())
		}
	}
}

func TestSaveLoadAndReplace(t *testing.T) {
	store := New(t.TempDir())
	if _, err := store.Load(); !errors.Is(err, ErrNoToken) {
		t.Fatalf("Load on empty directory = %v, want ErrNoToken", err)
	}
	for _, token := range []api.Secret{"shagt_first", "shagt_second"} {
		if err := store.Save(token); err != nil {
			t.Fatalf("Save: %v", err)
		}
		got, err := store.Load()
		if err != nil {
			t.Fatalf("Load: %v", err)
		}
		if got != token {
			t.Error("Load did not return the saved token")
		}
	}
	assertOnlyTokenFile(t, store.Dir())
}

func TestLoadRejectsUnexpectedContent(t *testing.T) {
	for _, content := range []string{"", "\n", "root:x:0:0", "shagt_", "shagt_a b", strings.Repeat("x", 2*maxFileBytes)} {
		dir := t.TempDir()
		if err := os.WriteFile(filepath.Join(dir, fileName), []byte(content), 0o600); err != nil {
			t.Fatal(err)
		}
		_, err := New(dir).Load()
		if !errors.Is(err, ErrNoToken) {
			t.Errorf("content %.20q: err = %v, want ErrNoToken", content, err)
		}
		if err != nil && strings.Contains(err.Error(), "root:x") {
			t.Errorf("error repeats the file content: %v", err)
		}
	}
}

func TestSaveRejectsMalformedToken(t *testing.T) {
	store := New(t.TempDir())
	if err := store.Save("not-a-token"); err == nil || strings.Contains(err.Error(), "not-a-token") {
		t.Errorf("Save = %v, want an error without the value", err)
	}
	assertOnlyTokenFile(t, store.Dir())
}

func TestMissingStateDir(t *testing.T) {
	store := New(filepath.Join(t.TempDir(), "missing"))
	if err := store.CheckWritable(); err == nil {
		t.Error("CheckWritable succeeded without a directory")
	}
	if err := store.Save("shagt_first"); err == nil {
		t.Error("Save succeeded without a directory")
	}
}

func TestCheckWritableLeavesNothingBehind(t *testing.T) {
	store := New(t.TempDir())
	if err := store.CheckWritable(); err != nil {
		t.Fatalf("CheckWritable: %v", err)
	}
	entries, err := os.ReadDir(store.Dir())
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 0 {
		t.Errorf("CheckWritable left %d files", len(entries))
	}
}
