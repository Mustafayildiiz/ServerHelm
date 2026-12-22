// Package token creates and hashes the secrets handed out to clients:
// 32-byte random tokens, short numeric codes, and JWT access tokens.
// Hashing rules follow docs/04-veritabani.md ("Bütünlük kuralları", rule 4).
package token

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"math/big"
)

const (
	randomBytes = 32
	codeDigits  = 6
)

// NewRandom returns a URL-safe token carrying 32 random bytes.
func NewRandom() (string, error) {
	b := make([]byte, randomBytes)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("generate random token: %w", err)
	}
	return base64.RawURLEncoding.EncodeToString(b), nil
}

// Hash returns the hex SHA-256 of a high-entropy token. Do not use it for short codes.
func Hash(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

// NewNumericCode returns a uniformly random 6-digit code, zero padded.
func NewNumericCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", fmt.Errorf("generate numeric code: %w", err)
	}
	return fmt.Sprintf("%0*d", codeDigits, n.Int64()), nil
}

// CodeHasher hashes short codes with HMAC-SHA256 keyed by TOKEN_PEPPER, because
// a plain hash of a 6-8 character code can be brute forced offline.
type CodeHasher struct {
	pepper []byte
}

// NewCodeHasher returns a CodeHasher; an empty pepper is rejected.
func NewCodeHasher(pepper string) (*CodeHasher, error) {
	if pepper == "" {
		return nil, errors.New("TOKEN_PEPPER is required")
	}
	return &CodeHasher{pepper: []byte(pepper)}, nil
}

// Hash returns the hex HMAC-SHA256 of code.
func (h *CodeHasher) Hash(code string) string {
	mac := hmac.New(sha256.New, h.pepper)
	mac.Write([]byte(code))
	return hex.EncodeToString(mac.Sum(nil))
}

// Matches compares code with a stored hash in constant time.
func (h *CodeHasher) Matches(code, storedHash string) bool {
	return hmac.Equal([]byte(h.Hash(code)), []byte(storedHash))
}
