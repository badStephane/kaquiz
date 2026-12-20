package httpapi

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/store"
)

const callerID int64 = 7

type fakeFinder struct {
	row    store.FindUserByEmailRow
	err    error
	got    *store.FindUserByEmailParams
	called bool
}

func (f *fakeFinder) FindUserByEmail(_ context.Context, p store.FindUserByEmailParams) (store.FindUserByEmailRow, error) {
	f.called = true
	f.got = &p
	return f.row, f.err
}

type searchBody struct {
	ID       int64  `json:"id"`
	Name     string `json:"name"`
	Avatar   string `json:"avatar"`
	Email    string `json:"email"`
	Relation string `json:"relation"`
}

func newSearchRouter(t *testing.T, finder userFinder) (http.Handler, string) {
	t.Helper()
	tokens := newTestTokens(t)
	token, err := tokens.Issue(callerID)
	if err != nil {
		t.Fatalf("issue token: %v", err)
	}
	return NewRouter(Deps{Tokens: tokens, UserSearch: finder}), token
}

func searchUser(t *testing.T, h http.Handler, token, email string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/api/users?email="+url.QueryEscape(email), nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestSearchUserRequiresAccessToken(t *testing.T) {
	finder := &fakeFinder{}
	h, _ := newSearchRouter(t, finder)

	rec := searchUser(t, h, "", "bob@example.com")

	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("status = %d, want 401", rec.Code)
	}
	if finder.called {
		t.Fatal("the database must not be queried without a valid token")
	}
}

func TestSearchUserReturnsTheUserAndTheRelation(t *testing.T) {
	avatar := "https://example.com/bob.png"
	finder := &fakeFinder{row: store.FindUserByEmailRow{
		ID: 42, Email: "bob@example.com", Name: "Bob", AvatarUrl: &avatar, Relation: "invite_sent",
	}}
	h, token := newSearchRouter(t, finder)

	rec := searchUser(t, h, token, "  Bob@Example.com ")

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200 (body %s)", rec.Code, rec.Body)
	}
	got := decodeBody[searchBody](t, rec)
	want := searchBody{ID: 42, Name: "Bob", Avatar: avatar, Email: "bob@example.com", Relation: "invite_sent"}
	if got != want {
		t.Fatalf("body = %+v, want %+v", got, want)
	}
	if finder.got.CallerID != callerID || finder.got.Email != "Bob@Example.com" {
		t.Fatalf("query params = %+v, want the caller and the trimmed email", *finder.got)
	}
	if cc := rec.Header().Get("Cache-Control"); cc != "no-store" {
		t.Fatalf("Cache-Control = %q, want no-store", cc)
	}
}

func TestSearchUserWithoutAvatarReturnsAnEmptyAvatar(t *testing.T) {
	finder := &fakeFinder{row: store.FindUserByEmailRow{ID: 42, Email: "bob@example.com", Relation: "none"}}
	h, token := newSearchRouter(t, finder)

	rec := searchUser(t, h, token, "bob@example.com")

	if got := decodeBody[searchBody](t, rec); got.Avatar != "" {
		t.Fatalf("avatar = %q, want empty", got.Avatar)
	}
}

func TestSearchUserRejectsMalformedEmails(t *testing.T) {
	for _, email := range []string{
		"",
		"   ",
		"bob",
		"bob@",
		"@example.com",
		"bob@@example.com",
		"Bob <bob@example.com>",
		"bob@example.com, eve@example.com",
		strings.Repeat("a", 250) + "@example.com",
	} {
		finder := &fakeFinder{}
		h, token := newSearchRouter(t, finder)

		rec := searchUser(t, h, token, email)

		if rec.Code != http.StatusBadRequest {
			t.Errorf("email %q: status = %d, want 400", email, rec.Code)
		}
		if finder.called {
			t.Errorf("email %q: the database must not be queried", email)
		}
	}
}

func TestSearchUserUnknownEmailIsNotFound(t *testing.T) {
	h, token := newSearchRouter(t, &fakeFinder{err: pgx.ErrNoRows})

	rec := searchUser(t, h, token, "nobody@example.com")

	if rec.Code != http.StatusNotFound {
		t.Fatalf("status = %d, want 404", rec.Code)
	}
}

func TestSearchUserOwnEmailIsBadRequest(t *testing.T) {
	finder := &fakeFinder{row: store.FindUserByEmailRow{ID: callerID, Email: "me@example.com", Relation: "none"}}
	h, token := newSearchRouter(t, finder)

	rec := searchUser(t, h, token, "me@example.com")

	if rec.Code != http.StatusBadRequest {
		t.Fatalf("status = %d, want 400", rec.Code)
	}
}

func TestSearchUserHidesInternalErrors(t *testing.T) {
	h, token := newSearchRouter(t, &fakeFinder{err: errors.New("connection reset by db.internal:5432")})

	rec := searchUser(t, h, token, "bob@example.com")

	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, want 500", rec.Code)
	}
	if strings.Contains(rec.Body.String(), "db.internal") {
		t.Fatalf("body leaks the cause: %s", rec.Body)
	}
}

func TestSearchUserOnlyAcceptsGet(t *testing.T) {
	h, token := newSearchRouter(t, &fakeFinder{})
	req := httptest.NewRequest(http.MethodPost, "/api/users?email=bob@example.com", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()

	h.ServeHTTP(rec, req)

	if rec.Code != http.StatusMethodNotAllowed {
		t.Fatalf("status = %d, want 405", rec.Code)
	}
}

// Every relation, computed by the real query.
func TestSearchUserRelationsAgainstTheDatabase(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_user_search")
	ctx := context.Background()
	seed := func(name string) store.User {
		t.Helper()
		u, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
			GoogleSub: "sub-" + name, Email: name + "@example.com", Name: name,
		})
		if err != nil {
			t.Fatalf("seed %s: %v", name, err)
		}
		return u
	}
	ana, bob, cara, dan, _ := seed("ana"), seed("bob"), seed("cara"), seed("dan"), seed("eve")
	invite := func(from, to store.User) {
		t.Helper()
		if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: from.ID, RecipientID: to.ID}); err != nil {
			t.Fatalf("invite: %v", err)
		}
	}
	invite(ana, bob)
	invite(cara, ana)
	invite(dan, ana)
	if n, err := q.AcceptInvite(ctx, store.AcceptInviteParams{SenderID: dan.ID, RecipientID: ana.ID}); err != nil || n != 1 {
		t.Fatalf("accept: %d, %v", n, err)
	}

	tokens := newTestTokens(t)
	token, err := tokens.Issue(ana.ID)
	if err != nil {
		t.Fatal(err)
	}
	h := NewRouter(Deps{Tokens: tokens, UserSearch: q})

	for email, want := range map[string]string{
		"BOB@Example.com":  "invite_sent",
		"cara@example.com": "invite_received",
		"dan@example.com":  "friend",
		"eve@example.com":  "none",
	} {
		rec := searchUser(t, h, token, email)
		if rec.Code != http.StatusOK {
			t.Errorf("%s: status = %d, want 200", email, rec.Code)
			continue
		}
		if got := decodeBody[searchBody](t, rec).Relation; got != want {
			t.Errorf("%s: relation = %q, want %q", email, got, want)
		}
	}
	if rec := searchUser(t, h, token, "ANA@example.com"); rec.Code != http.StatusBadRequest {
		t.Errorf("own email: status = %d, want 400", rec.Code)
	}
	if rec := searchUser(t, h, token, "zoe@example.com"); rec.Code != http.StatusNotFound {
		t.Errorf("unknown email: status = %d, want 404", rec.Code)
	}
}
