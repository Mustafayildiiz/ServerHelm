// Package migrate runs embedded golang-migrate SQL migrations against PostgreSQL.
package migrate

import (
	"context"
	"errors"
	"fmt"

	"github.com/golang-migrate/migrate/v4"
	pgx5 "github.com/golang-migrate/migrate/v4/database/pgx/v5"
	"github.com/golang-migrate/migrate/v4/source/iofs"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/jackc/pgx/v5/stdlib"

	"github.com/Mustafayildiiz/ServerHelm/backend/migrations"
)

const defaultSchema = "public"

// Up applies all pending migrations to schemaName (defaults to "public").
func Up(ctx context.Context, pool *pgxpool.Pool, schemaName string) error {
	return run(ctx, pool, schemaName, func(m *migrate.Migrate) error {
		return m.Up()
	})
}

// Down reverts all applied migrations in schemaName (defaults to "public").
func Down(ctx context.Context, pool *pgxpool.Pool, schemaName string) error {
	return run(ctx, pool, schemaName, func(m *migrate.Migrate) error {
		return m.Down()
	})
}

// Steps applies n migrations (positive = up, negative = down) in schemaName.
func Steps(ctx context.Context, pool *pgxpool.Pool, schemaName string, n int) error {
	return run(ctx, pool, schemaName, func(m *migrate.Migrate) error {
		return m.Steps(n)
	})
}

func run(_ context.Context, pool *pgxpool.Pool, schemaName string, fn func(*migrate.Migrate) error) error {
	if pool == nil {
		return errors.New("database pool is required")
	}
	if schemaName == "" {
		schemaName = defaultSchema
	}

	src, err := iofs.New(migrations.FS, ".")
	if err != nil {
		return fmt.Errorf("create migration source: %w", err)
	}

	sqlDB := stdlib.OpenDBFromPool(pool)
	driver, err := pgx5.WithInstance(sqlDB, &pgx5.Config{SchemaName: schemaName})
	if err != nil {
		_ = sqlDB.Close()
		return fmt.Errorf("create pgx migrate driver: %w", err)
	}

	m, err := migrate.NewWithInstance("iofs", src, "postgres", driver)
	if err != nil {
		_ = driver.Close()
		return fmt.Errorf("create migrator: %w", err)
	}
	defer func() {
		// stdlib.OpenDBFromPool's Close releases only the database/sql wrapper;
		// the caller's pgxpool.Pool remains open.
		_, _ = m.Close()
	}()

	if err := fn(m); err != nil && !errors.Is(err, migrate.ErrNoChange) {
		return fmt.Errorf("run migration: %w", err)
	}
	return nil
}
