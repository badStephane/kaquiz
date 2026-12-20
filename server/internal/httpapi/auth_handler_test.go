package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/badStephane/kaquiz/server/internal/auth"
	"github.com/badStephane/kaquiz/server/internal/db"
	"github.com/badStephane/kaquiz/server/internal/store"
	"github.com/badStephane/kaquiz/server/internal/testdb"
)

const testJWTSecret = "0123456789abcdef0123456789abcdef"

var anaIdentity = auth.GoogleIdentity{
	Subject: "sub-ana", Email: "ana@example.com", Name: "Ana", Picture: "https://example.com/ana.png",
}

type fakeGoogle struct {
	identity    auth.GoogleIdentity
	err         error
	hasDeadline *bool // set to whether Verify's context had a deadline
}

func (f fakeGoogle) Verify(ctx context.Context, _ string) (auth.GoogleIdentity, error) {
	if f.hasDeadline != nil {
		_, *f.hasDeadline = ctx.Deadline()
	}
	return f.identity, f.err
}

type fakeUsers struct {
	got    *store.UpsertUserFromGoogleParams
	user   store.User
	err    error
	called bool
}

func (f *fakeUsers) UpsertUserFromGoogle(_ context.Context, p store.UpsertUserFromGoogleParams) (store.User, error) {
	f.called = true
	f.got = &p
	return f.user, f.err
}

func (f *fakeUsers) GetUserByGoogleSub(context.Context, string) (store.User, error) {
	return f.user, f.err
}

func newTestTokens(t *testing.T) *auth.TokenIssuer {
	t.Helper()
	tokens, err := auth.NewTokenIssuer(testJWTSecret, time.Hour)
	if err != nil {
		t.Fatalf("new token issuer: %v", err)
	}
	return tokens
}

func newTestRouter(t *testing.T, google googleVerifier, users userStore) (http.Handler, *auth.TokenIssuer) {
	t.Helper()
	tokens := newTestTokens(t)
	return NewRouter(Deps{Google: google, Users: users, Tokens: tokens}), tokens
}

func postAuth(t *testing.T, h http.Handler, body string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/api/auth", strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func decodeBody[T any](t *testing.T, rec *httptest.ResponseRecorder) T {
	t.Helper()
	var v T
	if err := json.Unmarshal(rec.Body.Bytes(), &v); err != nil {
		t.Fatalf("decode %q: %v", rec.Body.String(), err)
	}
	return v
}

type errorBody struct {
	Error string `json:"error"`
}

func TestAuthReturnsAccessTokenForVerifiedGoogleUser(t *testing.T) {
	users := &fakeUsers{user: store.User{ID: 12}}
	h, tokens := newTestRouter(t, fakeGoogle{identity: anaIdentity}, users)

	rec := postAuth(t, h, `{"id_token":"google-token"}`)

	if rec.Code != http.StatusOK {
		t.Fatalf("want 200, got %d %s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("Content-Type = %q", ct)
	}
	body := decodeBody[struct {
		AccessToken string `json:"access_token"`
	}](t, rec)
	if id, err := tokens.Parse(body.AccessToken); err != nil || id != 12 {
		t.Fatalf("token should carry user 12, got %d (err %v)", id, err)
	}
	got := users.got
	if got.GoogleSub != "sub-ana" || got.Email != "ana@example.com" || got.Name != "Ana" ||
		got.AvatarUrl == nil || *got.AvatarUrl != anaIdentity.Picture {
		t.Fatalf("upsert params: %+v", got)
	}
}

func TestAuthStoresNoAvatarWhenGoogleHasNone(t *testing.T) {
	identity := anaIdentity
	identity.Picture = ""
	users := &fakeUsers{user: store.User{ID: 1}}
	h, _ := newTestRouter(t, fakeGoogle{identity: identity}, users)

	rec := postAuth(t, h, `{"id_token":"google-token"}`)

	if rec.Code != http.StatusOK || users.got.AvatarUrl != nil {
		t.Fatalf("code=%d avatar=%v", rec.Code, users.got.AvatarUrl)
	}
}

func TestAuthRejectsMalformedRequests(t *testing.T) {
	cases := map[string]string{
		"empty body":       ``,
		"invalid JSON":     `{"id_token":`,
		"not an object":    `["token"]`,
		"missing id_token": `{}`,
		"empty id_token":   `{"id_token":""}`,
		"wrong type":       `{"id_token":42}`,
		"too large":        `{"id_token":"` + strings.Repeat("a", authMaxBodyBytes) + `"}`,
	}
	for name, body := range cases {
		t.Run(name, func(t *testing.T) {
			users := &fakeUsers{}
			h, _ := newTestRouter(t, fakeGoogle{identity: anaIdentity}, users)

			rec := postAuth(t, h, body)

			if rec.Code != http.StatusBadRequest || users.called {
				t.Fatalf("want 400 without touching users, got %d (called %v)", rec.Code, users.called)
			}
			if decodeBody[errorBody](t, rec).Error == "" {
				t.Fatal("want an error message")
			}
		})
	}
}

func TestAuthRejectsInvalidGoogleToken(t *testing.T) {
	users := &fakeUsers{}
	h, _ := newTestRouter(t, fakeGoogle{err: auth.ErrInvalidGoogleToken}, users)

	rec := postAuth(t, h, `{"id_token":"forged"}`)

	if rec.Code != http.StatusBadRequest || users.called {
		t.Fatalf("want 400 without touching users, got %d (called %v)", rec.Code, users.called)
	}
}

func TestAuthReportsGoogleOutageAsUnavailable(t *testing.T) {
	users := &fakeUsers{}
	h, _ := newTestRouter(t, fakeGoogle{err: fmt.Errorf("%w: timeout", auth.ErrGoogleUnavailable)}, users)

	rec := postAuth(t, h, `{"id_token":"google-token"}`)

	if rec.Code != http.StatusServiceUnavailable || users.called {
		t.Fatalf("want 503 without touching users, got %d (called %v)", rec.Code, users.called)
	}
	if rec.Header().Get("Retry-After") == "" {
		t.Fatal("want a Retry-After header")
	}
}

func TestAuthBoundsTheGoogleCallWithADeadline(t *testing.T) {
	var hasDeadline bool
	h, _ := newTestRouter(t, fakeGoogle{identity: anaIdentity, hasDeadline: &hasDeadline}, &fakeUsers{user: store.User{ID: 1}})

	postAuth(t, h, `{"id_token":"google-token"}`)

	if !hasDeadline {
		t.Fatal("Verify should run with a deadline")
	}
}

func TestAuthResponseIsNotCacheable(t *testing.T) {
	h, _ := newTestRouter(t, fakeGoogle{identity: anaIdentity}, &fakeUsers{user: store.User{ID: 1}})

	rec := postAuth(t, h, `{"id_token":"google-token"}`)

	if got := rec.Header().Get("Cache-Control"); got != "no-store" {
		t.Fatalf("Cache-Control = %q", got)
	}
}

func TestAuthHidesInternalErrors(t *testing.T) {
	const secretDetail = "dial tcp 10.0.0.5:5432: connection refused"
	cases := map[string]struct {
		google fakeGoogle
		users  *fakeUsers
	}{
		"verifier failure": {fakeGoogle{err: errors.New(secretDetail)}, &fakeUsers{}},
		"store failure":    {fakeGoogle{identity: anaIdentity}, &fakeUsers{err: errors.New(secretDetail)}},
	}
	for name, c := range cases {
		t.Run(name, func(t *testing.T) {
			h, _ := newTestRouter(t, c.google, c.users)

			rec := postAuth(t, h, `{"id_token":"google-token"}`)

			if rec.Code != http.StatusInternalServerError {
				t.Fatalf("want 500, got %d", rec.Code)
			}
			if strings.Contains(rec.Body.String(), "10.0.0.5") {
				t.Fatalf("internal detail leaked: %s", rec.Body.String())
			}
		})
	}
}

func TestAuthOnlyAcceptsPost(t *testing.T) {
	h, _ := newTestRouter(t, fakeGoogle{identity: anaIdentity}, &fakeUsers{})
	req := httptest.NewRequest(http.MethodGet, "/api/auth", nil)
	rec := httptest.NewRecorder()

	h.ServeHTTP(rec, req)

	if rec.Code != http.StatusMethodNotAllowed {
		t.Fatalf("want 405, got %d", rec.Code)
	}
}

// newTestQueries returns queries on a fresh, migrated database.
func newTestQueries(t *testing.T, prefix string) *store.Queries {
	t.Helper()
	q, _ := newTestDB(t, prefix)
	return q
}

// newTestDB is newTestQueries with the pool too, for tests that check rows
// no query reads.
func newTestDB(t *testing.T, prefix string) (*store.Queries, *pgxpool.Pool) {
	t.Helper()
	adminURL := os.Getenv(testdb.EnvVar)
	if adminURL == "" {
		t.Skip("TEST_DATABASE_URL is not set; run `make db-up test` from server/")
	}
	ctx := context.Background()
	dbURL, drop, err := testdb.Create(ctx, adminURL, prefix)
	if err != nil {
		t.Fatal(err)
	}
	pool, err := db.Connect(ctx, dbURL)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		pool.Close()
		if err := drop(); err != nil {
			t.Error(err)
		}
	})
	if err := db.Migrate(ctx, pool); err != nil {
		t.Fatal(err)
	}
	return store.New(pool), pool
}

func TestAuthSignsTheSameGoogleAccountIntoTheSameUser(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_same_user")
	h, tokens := newTestRouter(t, fakeGoogle{identity: anaIdentity}, q)

	first := postAuth(t, h, `{"id_token":"google-token"}`)
	second := postAuth(t, h, `{"id_token":"google-token"}`)

	type tokenBody struct {
		AccessToken string `json:"access_token"`
	}
	id1, err1 := tokens.Parse(decodeBody[tokenBody](t, first).AccessToken)
	id2, err2 := tokens.Parse(decodeBody[tokenBody](t, second).AccessToken)
	if err1 != nil || err2 != nil || id1 != id2 {
		t.Fatalf("want one user, got %d (%v) and %d (%v)", id1, err1, id2, err2)
	}
}

// A user whose Google email changes to an address still held by another
// account must not be locked out: they sign in and keep their old email.
func TestAuthExistingUserSignsInWhenTheirNewEmailIsTaken(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_email_moved")
	ctx := context.Background()
	ana, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: anaIdentity.Subject, Email: "ana.old@example.com", Name: "Ana",
	})
	if err != nil {
		t.Fatalf("seed ana: %v", err)
	}
	if _, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: "sub-bob", Email: anaIdentity.Email, Name: "Bob",
	}); err != nil {
		t.Fatalf("seed bob: %v", err)
	}
	h, tokens := newTestRouter(t, fakeGoogle{identity: anaIdentity}, q)

	rec := postAuth(t, h, `{"id_token":"google-token"}`)

	if rec.Code != http.StatusOK {
		t.Fatalf("want 200, got %d %s", rec.Code, rec.Body.String())
	}
	body := decodeBody[struct {
		AccessToken string `json:"access_token"`
	}](t, rec)
	if id, err := tokens.Parse(body.AccessToken); err != nil || id != ana.ID {
		t.Fatalf("want a token for ana (%d), got %d (err %v)", ana.ID, id, err)
	}
	if stored, _ := q.GetUserByID(ctx, ana.ID); stored.Email != "ana.old@example.com" {
		t.Fatalf("ana's email should be unchanged, got %q", stored.Email)
	}
}

func TestAuthEmailTakenByAnotherAccountIsConflict(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_email_taken")
	if _, err := q.UpsertUserFromGoogle(context.Background(), store.UpsertUserFromGoogleParams{
		GoogleSub: "sub-previous-owner", Email: "ANA@example.com", Name: "Previous owner",
	}); err != nil {
		t.Fatalf("seed user: %v", err)
	}
	h, _ := newTestRouter(t, fakeGoogle{identity: anaIdentity}, q)

	rec := postAuth(t, h, `{"id_token":"google-token"}`)

	if rec.Code != http.StatusConflict {
		t.Fatalf("want 409, got %d %s", rec.Code, rec.Body.String())
	}
}
