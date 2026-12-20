// Package testdb creates throwaway Postgres databases for tests.
package testdb

import (
	"context"
	"fmt"
	"net/url"
	"os"

	"github.com/jackc/pgx/v5"
)

// EnvVar names the server the tests may create and drop databases on.
const EnvVar = "TEST_DATABASE_URL"

// Create makes an empty database named <prefix>_<pid> on the server at
// adminURL. It returns the new database's URL and a function that drops it.
func Create(ctx context.Context, adminURL, prefix string) (string, func() error, error) {
	dbURL, err := url.Parse(adminURL)
	if err != nil {
		return "", nil, fmt.Errorf("parse %s: %w", EnvVar, err)
	}
	admin, err := pgx.Connect(ctx, adminURL)
	if err != nil {
		return "", nil, fmt.Errorf("connect to %s: %w", EnvVar, err)
	}
	name := pgx.Identifier{fmt.Sprintf("%s_%d", prefix, os.Getpid())}
	if _, err := admin.Exec(ctx, "CREATE DATABASE "+name.Sanitize()); err != nil {
		_ = admin.Close(ctx)
		return "", nil, fmt.Errorf("create test database: %w", err)
	}
	dbURL.Path = "/" + name[0]

	drop := func() error {
		defer admin.Close(ctx) //nolint:errcheck // nothing to do on a failed close
		if _, err := admin.Exec(ctx, "DROP DATABASE "+name.Sanitize()+" WITH (FORCE)"); err != nil {
			return fmt.Errorf("drop test database: %w", err)
		}
		return nil
	}
	return dbURL.String(), drop, nil
}
