package db_test

import (
	"context"
	"errors"
	"fmt"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/badStephane/kaquiz/server/internal/db"
	"github.com/badStephane/kaquiz/server/internal/store"
	"github.com/badStephane/kaquiz/server/internal/testdb"
)

// Postgres error codes the API maps to HTTP statuses.
const (
	codeUniqueViolation     = "23505"
	codeCheckViolation      = "23514"
	codeForeignKeyViolation = "23503"
)

// testPool points at a throwaway database created by TestMain, or is nil
// when TEST_DATABASE_URL is not set.
var testPool *pgxpool.Pool

func TestMain(m *testing.M) {
	os.Exit(runWithTestDatabase(m))
}

// runWithTestDatabase creates kaquiz_test_<pid> on the server named by
// TEST_DATABASE_URL, migrates it, runs the tests and drops it.
func runWithTestDatabase(m *testing.M) int {
	adminURL := os.Getenv(testdb.EnvVar)
	if adminURL == "" {
		return m.Run() // each test that needs the database skips itself
	}
	ctx := context.Background()
	testURL, drop, err := testdb.Create(ctx, adminURL, "kaquiz_test")
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	defer func() {
		if err := drop(); err != nil {
			fmt.Fprintln(os.Stderr, err)
		}
	}()

	testPool, err = db.Connect(ctx, testURL)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	defer testPool.Close()
	if err := db.Migrate(ctx, testPool); err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	return m.Run()
}

// setup empties every table and returns the queries.
func setup(t *testing.T) (context.Context, *store.Queries) {
	t.Helper()
	if testPool == nil {
		t.Skip("TEST_DATABASE_URL is not set; run `make db-up test` from server/")
	}
	ctx := context.Background()
	_, err := testPool.Exec(ctx,
		"TRUNCATE locations, friendships, invites, users RESTART IDENTITY CASCADE")
	if err != nil {
		t.Fatalf("truncate: %v", err)
	}
	return ctx, store.New(testPool)
}

func newUser(t *testing.T, ctx context.Context, q *store.Queries, key string) store.User {
	t.Helper()
	u, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: "sub-" + key,
		Email:     key + "@example.com",
		Name:      "User " + key,
	})
	if err != nil {
		t.Fatalf("create user %s: %v", key, err)
	}
	return u
}

func befriend(t *testing.T, ctx context.Context, q *store.Queries, a, b store.User) {
	t.Helper()
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: a.ID, RecipientID: b.ID}); err != nil {
		t.Fatalf("invite: %v", err)
	}
	n, err := q.AcceptInvite(ctx, store.AcceptInviteParams{SenderID: a.ID, RecipientID: b.ID})
	if err != nil || n != 1 {
		t.Fatalf("accept: rows=%d err=%v", n, err)
	}
}

func requirePgError(t *testing.T, err error, code, constraint string) {
	t.Helper()
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) {
		t.Fatalf("want Postgres error %s (%s), got %v", code, constraint, err)
	}
	if pgErr.Code != code || pgErr.ConstraintName != constraint {
		t.Fatalf("want %s on %s, got %s on %s", code, constraint, pgErr.Code, pgErr.ConstraintName)
	}
}

func friendIDs(t *testing.T, ctx context.Context, q *store.Queries, u store.User) []int64 {
	t.Helper()
	rows, err := q.ListFriendsWithLocation(ctx, u.ID)
	if err != nil {
		t.Fatalf("list friends: %v", err)
	}
	ids := make([]int64, 0, len(rows))
	for _, r := range rows {
		ids = append(ids, r.ID)
	}
	return ids
}

func TestMigrateIsIdempotent(t *testing.T) {
	ctx, _ := setup(t)

	if err := db.Migrate(ctx, testPool); err != nil {
		t.Fatalf("second migrate: %v", err)
	}
	if err := testPool.Ping(ctx); err != nil {
		t.Fatalf("pool unusable after migrate: %v", err)
	}
}

func TestConnectRejectsInvalidURL(t *testing.T) {
	_, err := db.Connect(context.Background(), "not a url ://")

	if err == nil || !strings.Contains(err.Error(), "open database pool") {
		t.Fatalf("want an open error, got %v", err)
	}
}

func TestConnectFailsWhenDatabaseIsUnreachable(t *testing.T) {
	// Port 1 is reserved and never runs Postgres.
	const unreachable = "postgres://kaquiz:kaquiz@127.0.0.1:1/kaquiz?sslmode=disable&connect_timeout=2"

	_, err := db.Connect(context.Background(), unreachable)

	if err == nil || !strings.Contains(err.Error(), "reach database") {
		t.Fatalf("want a reach error, got %v", err)
	}
}

func TestMigrateFailsOnClosedPool(t *testing.T) {
	ctx, _ := setup(t)
	pool, err := db.Connect(ctx, testPool.Config().ConnString())
	if err != nil {
		t.Fatalf("connect: %v", err)
	}
	pool.Close()

	if err := db.Migrate(ctx, pool); err == nil {
		t.Fatal("want an error on a closed pool")
	}
}

func TestGetUserByID(t *testing.T) {
	ctx, q := setup(t)
	ana := newUser(t, ctx, q, "ana")

	got, err := q.GetUserByID(ctx, ana.ID)

	if err != nil || got.Email != ana.Email {
		t.Fatalf("want %s, got %+v (err %v)", ana.Email, got, err)
	}
	if _, err := q.GetUserByID(ctx, ana.ID+1); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatalf("unknown id: want ErrNoRows, got %v", err)
	}
}

func TestEmailIsUniqueIgnoringCase(t *testing.T) {
	ctx, q := setup(t)
	newUser(t, ctx, q, "ana")

	_, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: "sub-other", Email: "ANA@Example.com", Name: "Impostor",
	})

	requirePgError(t, err, codeUniqueViolation, "users_email_lower_key")
}

func TestGetUserByEmailIgnoresCase(t *testing.T) {
	ctx, q := setup(t)
	ana := newUser(t, ctx, q, "ana")

	got, err := q.GetUserByEmail(ctx, "Ana@EXAMPLE.com")

	if err != nil || got.ID != ana.ID {
		t.Fatalf("want user %d, got %d (err %v)", ana.ID, got.ID, err)
	}
	if _, err := q.GetUserByEmail(ctx, "nobody@example.com"); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatalf("unknown email: want ErrNoRows, got %v", err)
	}
}

func TestSignInAgainKeepsProfileEditsAndRefreshesEmail(t *testing.T) {
	ctx, q := setup(t)
	ana := newUser(t, ctx, q, "ana")
	newName := "Ana B."
	if _, err := q.UpdateUserProfile(ctx, store.UpdateUserProfileParams{ID: ana.ID, Name: &newName}); err != nil {
		t.Fatalf("update profile: %v", err)
	}

	again, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: ana.GoogleSub, Email: "ana.new@example.com", Name: "Name From Google",
	})

	if err != nil {
		t.Fatalf("second sign-in: %v", err)
	}
	if again.ID != ana.ID || again.Name != newName || again.Email != "ana.new@example.com" {
		t.Fatalf("got id=%d name=%q email=%q", again.ID, again.Name, again.Email)
	}
}

func TestUpdateProfileLeavesNilFieldsUnchanged(t *testing.T) {
	ctx, q := setup(t)
	ana := newUser(t, ctx, q, "ana")
	avatar := "https://example.com/ana.png"

	got, err := q.UpdateUserProfile(ctx, store.UpdateUserProfileParams{ID: ana.ID, AvatarUrl: &avatar})

	if err != nil {
		t.Fatalf("update: %v", err)
	}
	if got.Name != ana.Name || got.AvatarUrl == nil || *got.AvatarUrl != avatar {
		t.Fatalf("got name=%q avatar=%v", got.Name, got.AvatarUrl)
	}
}

func TestInviteToSelfIsRejected(t *testing.T) {
	ctx, q := setup(t)
	ana := newUser(t, ctx, q, "ana")

	_, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: ana.ID})

	requirePgError(t, err, codeCheckViolation, "invites_not_self")
}

func TestInviteToUnknownUserIsRejected(t *testing.T) {
	ctx, q := setup(t)
	ana := newUser(t, ctx, q, "ana")
	const unknownUserID = 999999

	_, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: unknownUserID})

	requirePgError(t, err, codeForeignKeyViolation, "invites_recipient_id_fkey")
}

func TestDuplicateInviteIsRejectedInBothDirections(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: bob.ID}); err != nil {
		t.Fatalf("first invite: %v", err)
	}

	_, sameWay := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: bob.ID})
	_, otherWay := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: bob.ID, RecipientID: ana.ID})

	requirePgError(t, sameWay, codeUniqueViolation, "invites_pair_key")
	requirePgError(t, otherWay, codeUniqueViolation, "invites_pair_key")
}

func TestInviteBetweenFriendsIsRejected(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	befriend(t, ctx, q, ana, bob)

	_, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: bob.ID, RecipientID: ana.ID})

	requirePgError(t, err, codeCheckViolation, "invites_not_friends")
}

// An invite sent while the pair's pending request is being accepted waits on
// invites_pair_key, then must fail once the friendship is committed.
func TestInviteRacingAcceptIsRejected(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: bob.ID}); err != nil {
		t.Fatalf("invite: %v", err)
	}
	tx, err := testPool.Begin(ctx)
	if err != nil {
		t.Fatalf("begin: %v", err)
	}
	defer tx.Rollback(ctx) //nolint:errcheck // no-op once committed
	if n, err := q.WithTx(tx).AcceptInvite(ctx, store.AcceptInviteParams{SenderID: ana.ID, RecipientID: bob.ID}); err != nil || n != 1 {
		t.Fatalf("accept: rows=%d err=%v", n, err)
	}

	inviteErr := make(chan error, 1)
	go func() {
		_, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: bob.ID})
		inviteErr <- err
	}()
	waitForBlockedQuery(t, ctx)
	if err := tx.Commit(ctx); err != nil {
		t.Fatalf("commit accept: %v", err)
	}

	requirePgError(t, <-inviteErr, codeCheckViolation, "invites_not_friends")
}

// waitForBlockedQuery returns once some session is waiting on a lock, so the
// race above really happens instead of running the two steps in sequence.
func waitForBlockedQuery(t *testing.T, ctx context.Context) {
	t.Helper()
	const timeout = 5 * time.Second
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		var waiting int
		err := testPool.QueryRow(ctx, "SELECT count(*) FROM pg_locks WHERE NOT granted").Scan(&waiting)
		if err != nil {
			t.Fatalf("read pg_locks: %v", err)
		}
		if waiting > 0 {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("no query blocked within %s", timeout)
}

func TestInvitesAreListedForBothSides(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: bob.ID}); err != nil {
		t.Fatalf("invite: %v", err)
	}

	incoming, errIn := q.ListIncomingInvites(ctx, bob.ID)
	outgoing, errOut := q.ListOutgoingInvites(ctx, ana.ID)

	if errIn != nil || len(incoming) != 1 || incoming[0].SenderID != ana.ID || incoming[0].SenderName != ana.Name {
		t.Fatalf("incoming for bob: %+v (err %v)", incoming, errIn)
	}
	if errOut != nil || len(outgoing) != 1 || outgoing[0].RecipientID != bob.ID {
		t.Fatalf("outgoing for ana: %+v (err %v)", outgoing, errOut)
	}
}

func TestAcceptInviteCreatesFriendshipForBoth(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")

	befriend(t, ctx, q, ana, bob)

	if ids := friendIDs(t, ctx, q, ana); len(ids) != 1 || ids[0] != bob.ID {
		t.Fatalf("ana's friends: %v", ids)
	}
	if ids := friendIDs(t, ctx, q, bob); len(ids) != 1 || ids[0] != ana.ID {
		t.Fatalf("bob's friends: %v", ids)
	}
	if incoming, _ := q.ListIncomingInvites(ctx, bob.ID); len(incoming) != 0 {
		t.Fatalf("invite should be gone, got %+v", incoming)
	}
}

func TestAcceptOrDeclineWithoutPendingInviteAffectsNothing(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: bob.ID}); err != nil {
		t.Fatalf("invite: %v", err)
	}

	// The sender cannot accept or decline their own request.
	accepted, errA := q.AcceptInvite(ctx, store.AcceptInviteParams{SenderID: bob.ID, RecipientID: ana.ID})
	declined, errD := q.DeclineInvite(ctx, store.DeclineInviteParams{SenderID: bob.ID, RecipientID: ana.ID})

	if errA != nil || errD != nil || accepted != 0 || declined != 0 {
		t.Fatalf("accepted=%d (%v) declined=%d (%v)", accepted, errA, declined, errD)
	}
}

func TestDeclineInviteRemovesItWithoutFriendship(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: bob.ID}); err != nil {
		t.Fatalf("invite: %v", err)
	}

	n, err := q.DeclineInvite(ctx, store.DeclineInviteParams{SenderID: ana.ID, RecipientID: bob.ID})

	if err != nil || n != 1 {
		t.Fatalf("decline: rows=%d err=%v", n, err)
	}
	if ids := friendIDs(t, ctx, q, bob); len(ids) != 0 {
		t.Fatalf("no friendship expected, got %v", ids)
	}
	// Declining frees the pair, so a new request is allowed.
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: bob.ID, RecipientID: ana.ID}); err != nil {
		t.Fatalf("new invite after decline: %v", err)
	}
}

func TestDeleteFriendshipWorksFromEitherSide(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	befriend(t, ctx, q, ana, bob)

	n, err := q.DeleteFriendship(ctx, store.DeleteFriendshipParams{UserID: bob.ID, FriendID: ana.ID})
	again, errAgain := q.DeleteFriendship(ctx, store.DeleteFriendshipParams{UserID: ana.ID, FriendID: bob.ID})

	if err != nil || n != 1 {
		t.Fatalf("delete: rows=%d err=%v", n, err)
	}
	if errAgain != nil || again != 0 {
		t.Fatalf("second delete: rows=%d err=%v", again, errAgain)
	}
	if ids := friendIDs(t, ctx, q, ana); len(ids) != 0 {
		t.Fatalf("ana still has friends: %v", ids)
	}
}

func TestFriendsListShowsLastKnownLocation(t *testing.T) {
	ctx, q := setup(t)
	ana, bob := newUser(t, ctx, q, "ana"), newUser(t, ctx, q, "bob")
	befriend(t, ctx, q, ana, bob)

	before, err := q.ListFriendsWithLocation(ctx, ana.ID)
	if err != nil || len(before) != 1 || before[0].Latitude != nil || before[0].RecordedAt != nil {
		t.Fatalf("friend without location: %+v (err %v)", before, err)
	}

	for _, p := range [][2]float64{{14.69, -17.44}, {14.70, -17.45}} {
		err := q.UpsertLocation(ctx, store.UpsertLocationParams{UserID: bob.ID, Latitude: p[0], Longitude: p[1]})
		if err != nil {
			t.Fatalf("upsert location: %v", err)
		}
	}

	after, err := q.ListFriendsWithLocation(ctx, ana.ID)
	if err != nil || len(after) != 1 {
		t.Fatalf("list: %+v (err %v)", after, err)
	}
	got := after[0]
	if got.Latitude == nil || *got.Latitude != 14.70 || *got.Longitude != -17.45 || got.RecordedAt == nil {
		t.Fatalf("want the latest position, got %+v", got)
	}
}

func TestLocationOutOfRangeIsRejected(t *testing.T) {
	ctx, q := setup(t)
	ana := newUser(t, ctx, q, "ana")

	errLat := q.UpsertLocation(ctx, store.UpsertLocationParams{UserID: ana.ID, Latitude: 91, Longitude: 0})
	errLng := q.UpsertLocation(ctx, store.UpsertLocationParams{UserID: ana.ID, Latitude: 0, Longitude: -181})

	requirePgError(t, errLat, codeCheckViolation, "locations_latitude_range")
	requirePgError(t, errLng, codeCheckViolation, "locations_longitude_range")
}
