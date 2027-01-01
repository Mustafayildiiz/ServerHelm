// Package tokenstore keeps the agent token in STATE_DIR/agent.token and the key of the
// terminal program in a folder of its own. A command run as root writes the file and the
// service reads it, usually as different users.
package tokenstore

import (
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strings"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/api"
)

const (
	fileName         = "agent.token"
	terminalFileName = "terminal.token"
	fileMode         = 0o600
	maxFileBytes     = 4096
)

// ErrNoToken means that the token file is missing or holds no agent token.
var ErrNoToken = errors.New("no agent token")

// Store reads and writes the token file.
type Store struct {
	dir      string
	fileName string
	valid    func(api.Secret) bool

	// Replaced in tests, which usually do not run as root.
	euid  func() int
	chown func(f *os.File, uid, gid int) error
}

// New returns a store for the given STATE_DIR. The directory must exist.
func New(dir string) *Store {
	return &Store{dir: dir, fileName: fileName, valid: api.Secret.IsAgentToken, euid: os.Geteuid, chown: (*os.File).Chown}
}

// NewTerminal returns a store for the key of the terminal program.
func NewTerminal(dir string) *Store {
	s := New(dir)
	s.fileName, s.valid = terminalFileName, api.Secret.IsTerminalToken
	return s
}

// Dir returns the STATE_DIR of the store.
func (s *Store) Dir() string {
	return s.dir
}

// Load returns the saved token. The error wraps ErrNoToken when there is none,
// and never contains the content of the file.
func (s *Store) Load() (api.Secret, error) {
	f, err := os.Open(filepath.Join(s.dir, s.fileName))
	if errors.Is(err, fs.ErrNotExist) {
		return "", ErrNoToken
	}
	if err != nil {
		return "", fmt.Errorf("open token file: %w", err)
	}
	defer f.Close()

	content, err := io.ReadAll(io.LimitReader(f, maxFileBytes))
	if err != nil {
		return "", fmt.Errorf("read token file: %w", err)
	}
	token := api.Secret(strings.TrimSpace(string(content)))
	if !s.valid(token) {
		return "", fmt.Errorf("%w: %s has unexpected content", ErrNoToken, s.fileName)
	}
	return token, nil
}

// CheckWritable reports whether Save can work. The backend hands out a token
// only once, so this is checked before pairing starts.
func (s *Store) CheckWritable() error {
	f, err := s.createTemp()
	if err != nil {
		return err
	}
	defer func() { _ = os.Remove(f.Name()) }()
	return f.Close()
}

// Save replaces the token file atomically. The file is readable by its owner
// only; when running as root the owner is the owner of STATE_DIR, because the
// agent service reads the file as that user.
func (s *Store) Save(token api.Secret) (err error) {
	if !s.valid(token) {
		return errors.New("refusing to save a malformed token")
	}
	f, err := s.createTemp()
	if err != nil {
		return err
	}
	defer func() {
		if err != nil {
			_ = f.Close()
			_ = os.Remove(f.Name())
		}
	}()

	if _, err := f.WriteString(string(token) + "\n"); err != nil {
		return fmt.Errorf("write token file: %w", err)
	}
	if err := f.Sync(); err != nil {
		return fmt.Errorf("sync token file: %w", err)
	}
	if err := f.Close(); err != nil {
		return fmt.Errorf("close token file: %w", err)
	}
	if err := os.Rename(f.Name(), filepath.Join(s.dir, s.fileName)); err != nil {
		return fmt.Errorf("replace token file: %w", err)
	}
	return nil
}

// createTemp creates an empty file in STATE_DIR with the final mode and owner,
// so that the token is never on disk with wider access.
func (s *Store) createTemp() (*os.File, error) {
	f, err := os.CreateTemp(s.dir, "."+s.fileName+"-*")
	if err != nil {
		return nil, fmt.Errorf("create token file: %w", err)
	}
	if err := s.prepare(f); err != nil {
		_ = f.Close()
		_ = os.Remove(f.Name())
		return nil, err
	}
	return f, nil
}

func (s *Store) prepare(f *os.File) error {
	if err := f.Chmod(fileMode); err != nil {
		return fmt.Errorf("set token file mode: %w", err)
	}
	if s.euid() != 0 {
		return nil
	}
	uid, gid, err := dirOwner(s.dir)
	if err != nil {
		return fmt.Errorf("read owner of state directory: %w", err)
	}
	if err := s.chown(f, uid, gid); err != nil {
		return fmt.Errorf("set token file owner: %w", err)
	}
	return nil
}
