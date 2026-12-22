// Package migrations embeds SQL schema migrations.
package migrations

import "embed"

// FS holds all up/down SQL migration files.
//
//go:embed *.sql
var FS embed.FS
