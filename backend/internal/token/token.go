// Package token creates and hashes the secrets handed out to clients:
// 32-byte random tokens and agent keys, short codes, and JWT access tokens.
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
	"strings"
	"unicode"
)

const (
	randomBytes = 32
	codeDigits  = 6

	// codeAlphabet has no characters that are easily confused, such as 0 and O.
	codeAlphabet = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
	codeGroup    = 4

	agentKeyPrefix    = "shagt_"
	terminalKeyPrefix = "shtrm_"
)

// NewRandom returns a URL-safe token carrying 32 random bytes.
func NewRandom() (string, error) {
	b := make([]byte, randomBytes)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("generate random token: %w", err)
	}
	return base64.RawURLEncoding.EncodeToString(b), nil
}

// NewAgentKey returns the long-lived key of a paired agent.
func NewAgentKey() (string, error) {
	random, err := NewRandom()
	if err != nil {
		return "", err
	}
	return agentKeyPrefix + random, nil
}

// IsAgentKey reports whether raw has the form of an agent key, valid or not.
func IsAgentKey(raw string) bool {
	return strings.HasPrefix(raw, agentKeyPrefix)
}

// NewTerminalKey returns the key of a terminal program.
func NewTerminalKey() (string, error) {
	random, err := NewRandom()
	if err != nil {
		return "", err
	}
	return terminalKeyPrefix + random, nil
}

// IsTerminalKey reports whether raw has the form of a terminal key, valid or not.
func IsTerminalKey(raw string) bool {
	return strings.HasPrefix(raw, terminalKeyPrefix)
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

// NewCode returns a uniformly random code of n characters that people can read and
// type. Show it with FormatCode; read it back with NormalizeCode.
func NewCode(n int) (string, error) {
	size := big.NewInt(int64(len(codeAlphabet)))
	code := make([]byte, n)
	for i := range code {
		index, err := rand.Int(rand.Reader, size)
		if err != nil {
			return "", fmt.Errorf("generate code: %w", err)
		}
		code[i] = codeAlphabet[index.Int64()]
	}
	return string(code), nil
}

// FormatCode groups a code for display: K7F29QXM becomes K7F2-9QXM.
func FormatCode(code string) string {
	var b strings.Builder
	for i, c := range []byte(code) {
		if i > 0 && i%codeGroup == 0 {
			b.WriteByte('-')
		}
		b.WriteByte(c)
	}
	return b.String()
}

// NormalizeCode undoes FormatCode and accepts lower case and stray spaces.
func NormalizeCode(typed string) string {
	return strings.Map(func(r rune) rune {
		if r == '-' || unicode.IsSpace(r) {
			return -1
		}
		return unicode.ToUpper(r)
	}, typed)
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
