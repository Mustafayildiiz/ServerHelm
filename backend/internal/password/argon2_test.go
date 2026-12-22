package password

import (
	"errors"
	"strings"
	"testing"
)

func TestHashAndVerify(t *testing.T) {
	h1, err := Hash("CorrectHorseBatteryStaple!")
	if err != nil {
		t.Fatalf("Hash: %v", err)
	}
	if !strings.HasPrefix(h1, "$argon2id$v=19$m=65536,t=3,p=2$") {
		t.Fatalf("unexpected hash prefix: %q", h1)
	}

	ok, err := Verify("CorrectHorseBatteryStaple!", h1)
	if err != nil || !ok {
		t.Fatalf("Verify(correct) = (%v, %v), want (true, nil)", ok, err)
	}

	ok, err = Verify("wrong-password", h1)
	if err != nil || ok {
		t.Fatalf("Verify(wrong) = (%v, %v), want (false, nil)", ok, err)
	}

	h2, err := Hash("CorrectHorseBatteryStaple!")
	if err != nil {
		t.Fatalf("Hash second: %v", err)
	}
	if h1 == h2 {
		t.Error("expected distinct random salts to produce distinct hashes")
	}
}

func TestVerifyMalformedHash(t *testing.T) {
	cases := []string{
		"",
		"plaintext",
		"$bcrypt$v=19$m=65536,t=3,p=2$aa$bb",
		"$argon2id$v=18$m=65536,t=3,p=2$aa$bb",
		"$argon2id$v=19$m=0,t=3,p=2$aa$bb",
		"$argon2id$v=19$m=65536,t=3$aa$bb",
		"$argon2id$v=19$m=65536,t=3,p=2$!!!$bb",
		"$argon2id$v=19$m=65536,t=3,p=2$YWJj$!!!",
	}
	for _, c := range cases {
		ok, err := Verify("pass", c)
		if ok || !errors.Is(err, ErrInvalidHash) {
			t.Errorf("Verify(%q) = (%v, %v), want (false, ErrInvalidHash)", c, ok, err)
		}
	}
}
