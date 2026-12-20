package httpapi

import (
	"errors"

	"github.com/jackc/pgx/v5/pgconn"
)

// Constraint names from the migrations that handlers turn into statuses.
const constraintUserEmail = "users_email_lower_key"

// violates reports whether err is Postgres refusing a write because of the
// named constraint.
func violates(err error, constraint string) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.ConstraintName == constraint
}
