package seed_test

import (
	"context"
	"errors"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/password"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/seed"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/testdb"
)

func TestSeedRejectsProduction(t *testing.T) {
	err := seed.Run(context.Background(), nil, "production")
	if !errors.Is(err, seed.ErrProductionForbidden) {
		t.Fatalf("err = %v, want ErrProductionForbidden", err)
	}
}

func TestSeedIdempotentAndExactData(t *testing.T) {
	t.Parallel()
	pool := testdb.Open(t)
	ctx := context.Background()

	if err := seed.Run(ctx, pool, "development"); err != nil {
		t.Fatalf("first seed.Run: %v", err)
	}
	if err := seed.Run(ctx, pool, "development"); err != nil {
		t.Fatalf("second seed.Run: %v", err)
	}

	checks := []struct {
		query string
		want  int
	}{
		{`SELECT count(*) FROM users WHERE email_verified_at IS NOT NULL`, 4},
		{`SELECT count(*) FROM servers WHERE name = 'Ev Sunucusu' AND status = 'pending'`, 1},
		{`SELECT count(*) FROM server_members`, 4},
		{`SELECT count(*) FROM services WHERE status = 'stopped'`, 3},
		{`SELECT count(*) FROM alert_rules`, 6},
		{`SELECT count(*) FROM service_permissions`, 2},
		{`SELECT count(*) FROM member_permissions`, 11}, // ten of the admin, and the operator acknowledges alerts
	}
	for _, c := range checks {
		var got int
		if err := pool.QueryRow(ctx, c.query).Scan(&got); err != nil {
			t.Fatalf("%s: %v", c.query, err)
		}
		if got != c.want {
			t.Errorf("%s = %d, want %d", c.query, got, c.want)
		}
	}

	// Verify seeded user password hash validates against DevPassword.
	var pwHash string
	if err := pool.QueryRow(ctx, `SELECT password_hash FROM users WHERE email = 'sahip@serverhelm.test'`).Scan(&pwHash); err != nil {
		t.Fatalf("load owner password hash: %v", err)
	}
	ok, err := password.Verify(seed.DevPassword, pwHash)
	if err != nil || !ok {
		t.Fatalf("Verify(DevPassword) = (%v, %v), want (true, nil)", ok, err)
	}
}
