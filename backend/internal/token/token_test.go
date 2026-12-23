package token_test

import (
	"encoding/base64"
	"errors"
	"regexp"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

func TestNewRandom(t *testing.T) {
	a, err := token.NewRandom()
	if err != nil {
		t.Fatal(err)
	}
	b, _ := token.NewRandom()
	raw, err := base64.RawURLEncoding.DecodeString(a)
	if err != nil || len(raw) != 32 || a == b {
		t.Fatalf("NewRandom returned %d bytes (err %v), equal=%v", len(raw), err, a == b)
	}
}

func TestNumericCodeAndHasher(t *testing.T) {
	code, err := token.NewNumericCode()
	if err != nil || !regexp.MustCompile(`^\d{6}$`).MatchString(code) {
		t.Fatalf("NewNumericCode = %q, %v", code, err)
	}
	h, err := token.NewCodeHasher("pepper-a")
	if err != nil {
		t.Fatal(err)
	}
	other, _ := token.NewCodeHasher("pepper-b")
	if !h.Matches(code, h.Hash(code)) || h.Matches(code+"0", h.Hash(code)) || other.Matches(code, h.Hash(code)) {
		t.Error("CodeHasher.Matches is wrong")
	}
	if h.Hash(code) == token.Hash(code) {
		t.Error("code hash must depend on the pepper")
	}
	if _, err := token.NewCodeHasher(""); err == nil {
		t.Error("empty pepper accepted")
	}
}

func TestCodes(t *testing.T) {
	seen := map[rune]bool{}
	for range 200 {
		code, err := token.NewCode(8)
		if err != nil || !regexp.MustCompile(`^[2-9A-HJKMNP-Z]{8}$`).MatchString(code) {
			t.Fatalf("NewCode = %q, %v", code, err)
		}
		for _, r := range code {
			seen[r] = true
		}
		if got := token.NormalizeCode(token.FormatCode(code)); got != code {
			t.Fatalf("NormalizeCode(FormatCode(%q)) = %q", code, got)
		}
	}
	if len(seen) != 31 { // each character is missing with probability 1e-23
		t.Errorf("%d different characters, want 31", len(seen))
	}

	for code, want := range map[string]string{"K7F29QXM": "K7F2-9QXM", "K7F29QXMK7F2": "K7F2-9QXM-K7F2", "": ""} {
		if got := token.FormatCode(code); got != want {
			t.Errorf("FormatCode(%q) = %q, want %q", code, got, want)
		}
	}
	for typed, want := range map[string]string{" k7f2-9qxm\n": "K7F29QXM", "K7F2 9QXM": "K7F29QXM", "--": ""} {
		if got := token.NormalizeCode(typed); got != want {
			t.Errorf("NormalizeCode(%q) = %q, want %q", typed, got, want)
		}
	}
}

func TestAgentKey(t *testing.T) {
	a, err := token.NewAgentKey()
	if err != nil {
		t.Fatal(err)
	}
	b, _ := token.NewAgentKey()
	random, _ := token.NewRandom()
	if a == b || len(a) != len("shagt_")+len(random) || !token.IsAgentKey(a) || token.IsAgentKey("x"+a) || token.IsAgentKey("") {
		t.Error("agent keys are wrong")
	}
}

func TestAccessTokens(t *testing.T) {
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	at, err := token.NewAccessTokens("test-secret", 15*time.Minute, clk)
	if err != nil {
		t.Fatal(err)
	}
	want := token.Claims{UserID: uuid.New(), FamilyID: uuid.New()}
	raw, err := at.Issue(want)
	if err != nil {
		t.Fatal(err)
	}
	if got, err := at.Parse(raw); err != nil || got != want {
		t.Fatalf("Parse = %v, %v", got, err)
	}

	foreign, _ := token.NewAccessTokens("other-secret", 15*time.Minute, clk)
	foreignRaw, _ := foreign.Issue(want)

	sign := func(method jwt.SigningMethod, key any, claims jwt.MapClaims) string {
		s, err := jwt.NewWithClaims(method, claims).SignedString(key)
		if err != nil {
			t.Fatal(err)
		}
		return s
	}
	full := func() jwt.MapClaims {
		return jwt.MapClaims{"sub": want.UserID.String(), "fam": want.FamilyID.String(), "exp": clk.Now().Add(time.Minute).Unix()}
	}
	noExp := full()
	delete(noExp, "exp")
	noFam := full()
	delete(noFam, "fam")

	invalid := map[string]string{
		"empty":        "",
		"garbage":      "a.b.c",
		"agent key":    "shagt_x",
		"other secret": foreignRaw,
		"alg none":     sign(jwt.SigningMethodNone, jwt.UnsafeAllowNoneSignatureType, full()),
		"alg HS512":    sign(jwt.SigningMethodHS512, []byte("test-secret"), full()),
		"no exp":       sign(jwt.SigningMethodHS256, []byte("test-secret"), noExp),
		"no fam":       sign(jwt.SigningMethodHS256, []byte("test-secret"), noFam),
	}
	for name, raw := range invalid {
		if _, err := at.Parse(raw); !errors.Is(err, token.ErrInvalid) {
			t.Errorf("%s: err = %v, want ErrInvalid", name, err)
		}
	}

	clk.Advance(15 * time.Minute)
	if _, err := at.Parse(raw); !errors.Is(err, token.ErrExpired) {
		t.Errorf("expired: err = %v, want ErrExpired", err)
	}
	// A forged token must never look like a merely expired one.
	if _, err := at.Parse(foreignRaw); !errors.Is(err, token.ErrInvalid) {
		t.Errorf("expired foreign token: err = %v, want ErrInvalid", err)
	}
	if _, err := token.NewAccessTokens("", time.Minute, clk); err == nil {
		t.Error("empty secret accepted")
	}
}
