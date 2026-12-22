// Package password provides argon2id password hashing and constant-time verification.
package password

import (
	"crypto/rand"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"fmt"
	"strconv"
	"strings"

	"golang.org/x/crypto/argon2"
)

const (
	defaultMemory      uint32 = 64 * 1024 // 64 MiB
	defaultIterations  uint32 = 3
	defaultParallelism uint8  = 2
	saltLen                   = 16
	keyLen             uint32 = 32
)

// ErrInvalidHash is returned when an encoded password hash cannot be parsed.
var ErrInvalidHash = errors.New("invalid password hash format")

// Hash returns an argon2id PHC-formatted hash for plain.
func Hash(plain string) (string, error) {
	salt := make([]byte, saltLen)
	if _, err := rand.Read(salt); err != nil {
		return "", fmt.Errorf("generate salt: %w", err)
	}
	sum := argon2.IDKey([]byte(plain), salt, defaultIterations, defaultMemory, defaultParallelism, keyLen)
	b64Salt := base64.RawStdEncoding.EncodeToString(salt)
	b64Sum := base64.RawStdEncoding.EncodeToString(sum)
	return fmt.Sprintf("$argon2id$v=%d$m=%d,t=%d,p=%d$%s$%s",
		argon2.Version, defaultMemory, defaultIterations, defaultParallelism, b64Salt, b64Sum), nil
}

// Verify checks whether plain matches an argon2id PHC-formatted hash.
func Verify(plain, encoded string) (bool, error) {
	parts := strings.Split(encoded, "$")
	if len(parts) != 6 || parts[0] != "" || parts[1] != "argon2id" {
		return false, ErrInvalidHash
	}
	if parts[2] != fmt.Sprintf("v=%d", argon2.Version) {
		return false, ErrInvalidHash
	}
	mem, iter, par, err := parseParams(parts[3])
	if err != nil {
		return false, ErrInvalidHash
	}
	salt, err := base64.RawStdEncoding.DecodeString(parts[4])
	if err != nil || len(salt) == 0 {
		return false, ErrInvalidHash
	}
	expected, err := base64.RawStdEncoding.DecodeString(parts[5])
	if err != nil || len(expected) == 0 {
		return false, ErrInvalidHash
	}

	got := argon2.IDKey([]byte(plain), salt, iter, mem, par, uint32(len(expected)))
	return subtle.ConstantTimeCompare(got, expected) == 1, nil
}

func parseParams(s string) (mem, iter uint32, par uint8, err error) {
	fields := strings.Split(s, ",")
	if len(fields) != 3 {
		return 0, 0, 0, ErrInvalidHash
	}
	parse := func(field, prefix string) (uint64, error) {
		val, ok := strings.CutPrefix(field, prefix)
		if !ok {
			return 0, ErrInvalidHash
		}
		n, perr := strconv.ParseUint(val, 10, 32)
		if perr != nil || n == 0 {
			return 0, ErrInvalidHash
		}
		return n, nil
	}
	m, err := parse(fields[0], "m=")
	if err != nil {
		return 0, 0, 0, err
	}
	t, err := parse(fields[1], "t=")
	if err != nil {
		return 0, 0, 0, err
	}
	p, err := parse(fields[2], "p=")
	if err != nil || p > 255 {
		return 0, 0, 0, ErrInvalidHash
	}
	return uint32(m), uint32(t), uint8(p), nil
}
