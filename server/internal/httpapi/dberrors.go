package httpapi

import (
	"errors"

	"github.com/jackc/pgx/v5/pgconn"
)

// Constraint names from the migrations that handlers turn into statuses.
const (
	constraintUserEmail       = "users_email_lower_key"
	constraintInviteSelf      = "invites_not_self"
	constraintInvitePair      = "invites_pair_key"
	constraintInviteFriends   = "invites_not_friends" // raised by a trigger
	constraintInviteRecipient = "invites_recipient_id_fkey"
	constraintInviteSender    = "invites_sender_id_fkey"
	constraintLocationUser    = "locations_user_id_fkey"
	constraintLatitudeRange   = "locations_latitude_range"
	constraintLongitudeRange  = "locations_longitude_range"
)

// violates reports whether err is Postgres refusing a write because of the
// named constraint.
func violates(err error, constraint string) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.ConstraintName == constraint
}
