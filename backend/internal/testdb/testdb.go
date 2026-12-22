// Package testdb creates isolated temporary PostgreSQL schemas for parallel integration tests.
package testdb

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"os"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/migrate"
)

// OpenEmpty creates a unique temporary schema and returns a pool whose
// search_path points to that schema. Tests are skipped when TEST_DATABASE_URL is unset.
func OpenEmpty(t *testing.T) (*pgxpool.Pool, string) {
	t.Helper()

	dsn := os.Getenv("TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TEST_DATABASE_URL is not set; skipping database integration test")
	}

	var b [8]byte
	if _, err := rand.Read(b[:]); err != nil {
		t.Fatalf("generate schema suffix: %v", err)
	}
	schema := "test_" + hex.EncodeToString(b[:])

	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	adminPool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatalf("connect admin pool: %v", err)
	}

	ident := pgx.Identifier{schema}.Sanitize()
	if _, err := adminPool.Exec(ctx, "CREATE SCHEMA "+ident); err != nil {
		adminPool.Close()
		t.Fatalf("create temp schema %s: %v", schema, err)
	}

	cfg, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		_, _ = adminPool.Exec(ctx, "DROP SCHEMA IF EXISTS "+ident+" CASCADE")
		adminPool.Close()
		t.Fatalf("parse TEST_DATABASE_URL: %v", err)
	}
	cfg.ConnConfig.RuntimeParams["search_path"] = schema + ",public"

	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		_, _ = adminPool.Exec(ctx, "DROP SCHEMA IF EXISTS "+ident+" CASCADE")
		adminPool.Close()
		t.Fatalf("connect schema pool: %v", err)
	}

	t.Cleanup(func() {
		pool.Close()
		dropCtx, dropCancel := context.WithTimeout(context.Background(), 15*time.Second)
		defer dropCancel()
		_, _ = adminPool.Exec(dropCtx, "DROP SCHEMA IF EXISTS "+ident+" CASCADE")
		adminPool.Close()
	})

	return pool, schema
}

// Open creates a unique temporary schema, applies all migrations, and returns the pool.
func Open(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool, schema := OpenEmpty(t)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if err := migrate.Up(ctx, pool, schema); err != nil {
		t.Fatalf("migrate up in %s: %v", schema, err)
	}
	return pool
}
