package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/badStephane/kaquiz/server/internal/store"
)

type fakeFriends struct {
	rows      []store.ListFriendsWithLocationRow
	deleted   int64 // rows DeleteFriendship reports
	err       error
	gotID     *int64
	gotDelete *store.DeleteFriendshipParams
}

func (f *fakeFriends) DeleteFriendship(_ context.Context, arg store.DeleteFriendshipParams) (int64, error) {
	f.gotDelete = &arg
	return f.deleted, f.err
}

func (f *fakeFriends) ListFriendsWithLocation(_ context.Context, userID int64) ([]store.ListFriendsWithLocationRow, error) {
	f.gotID = &userID
	return f.rows, f.err
}

// friendBody mirrors the swagger item; Location stays raw so a test can
// tell null from missing and see the coordinates' JSON types.
type friendBody struct {
	ID       int64           `json:"id"`
	Name     string          `json:"name"`
	Avatar   string          `json:"avatar"`
	Location json.RawMessage `json:"location"`
}

func newFriendsRouter(t *testing.T, friends friendStore) (http.Handler, string) {
	t.Helper()
	tokens := newTestTokens(t)
	token, err := tokens.Issue(callerID)
	if err != nil {
		t.Fatalf("issue token: %v", err)
	}
	return NewRouter(Deps{Tokens: tokens, Friends: friends}), token
}

func getFriends(t *testing.T, h http.Handler, token string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/api/friends", nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func ptr[T any](v T) *T { return &v }

func TestListFriendsRequiresAccessToken(t *testing.T) {
	friends := &fakeFriends{}
	h, _ := newFriendsRouter(t, friends)

	rec := getFriends(t, h, "")

	if rec.Code != http.StatusUnauthorized || friends.gotID != nil {
		t.Fatalf("status %d, queried %v; want 401 and no query", rec.Code, friends.gotID != nil)
	}
}

func TestListFriendsReturnsPositionsAsStrings(t *testing.T) {
	at := time.Date(2026, 12, 20, 19, 33, 12, 500_000_000, time.FixedZone("Dakar", 0))
	friends := &fakeFriends{rows: []store.ListFriendsWithLocationRow{{
		ID: 3, Name: "Awa Diop", AvatarUrl: ptr("https://example.com/awa.png"),
		Latitude: ptr(14.6928), Longitude: ptr(-17.4467), RecordedAt: &at,
	}}}
	h, token := newFriendsRouter(t, friends)

	rec := getFriends(t, h, token)

	want := `[{"id":3,"name":"Awa Diop","avatar":"https://example.com/awa.png",` +
		`"location":{"latitude":"14.6928","longitude":"-17.4467","timestamp":"2026-12-20T19:33:12.5Z"}}]`
	if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != want {
		t.Fatalf("status %d, body %s; want 200 and %s", rec.Code, rec.Body.String(), want)
	}
	if friends.gotID == nil || *friends.gotID != callerID {
		t.Fatalf("queried for %v, want the caller %d", friends.gotID, callerID)
	}
	if rec.Header().Get("Cache-Control") != "no-store" {
		t.Fatalf("Cache-Control = %q, want no-store", rec.Header().Get("Cache-Control"))
	}
}

func TestListFriendsWritesCoordinatesWithoutExponent(t *testing.T) {
	friends := &fakeFriends{rows: []store.ListFriendsWithLocationRow{{
		ID: 3, Name: "Awa", Latitude: ptr(0.000001), Longitude: ptr(-180.0), RecordedAt: ptr(time.Unix(0, 0)),
	}}}
	h, token := newFriendsRouter(t, friends)

	body := getFriends(t, h, token).Body.String()

	if !strings.Contains(body, `"latitude":"0.000001"`) || !strings.Contains(body, `"longitude":"-180"`) {
		t.Fatalf("body %s; want plain decimal strings", body)
	}
}

func TestListFriendsGivesANullLocationToAFriendWhoNeverSentOne(t *testing.T) {
	friends := &fakeFriends{rows: []store.ListFriendsWithLocationRow{{ID: 4, Name: "Omar"}}}
	h, token := newFriendsRouter(t, friends)

	rec := getFriends(t, h, token)

	want := `[{"id":4,"name":"Omar","avatar":"","location":null}]`
	if strings.TrimSpace(rec.Body.String()) != want {
		t.Fatalf("body %s, want %s", rec.Body.String(), want)
	}
}

func TestListFriendsAnswersAnEmptyListNotNull(t *testing.T) {
	h, token := newFriendsRouter(t, &fakeFriends{})

	rec := getFriends(t, h, token)

	if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != "[]" {
		t.Fatalf("status %d, body %q; want 200 and []", rec.Code, rec.Body.String())
	}
}

func TestListFriendsHidesInternalErrors(t *testing.T) {
	h, token := newFriendsRouter(t, &fakeFriends{err: errors.New("connection reset by db-host-1")})

	rec := getFriends(t, h, token)

	if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db-host-1") {
		t.Fatalf("status %d, body %q; want a generic 500", rec.Code, rec.Body.String())
	}
}

func TestListFriendsAgainstTheDatabase(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_friends")
	ctx := context.Background()
	user := func(sub, email, name string) store.User {
		u, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{GoogleSub: sub, Email: email, Name: name})
		if err != nil {
			t.Fatalf("seed %s: %v", name, err)
		}
		return u
	}
	befriend := func(a, b store.User) {
		if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: a.ID, RecipientID: b.ID}); err != nil {
			t.Fatal(err)
		}
		if n, err := q.AcceptInvite(ctx, store.AcceptInviteParams{SenderID: a.ID, RecipientID: b.ID}); err != nil || n != 1 {
			t.Fatalf("accept: %d, %v", n, err)
		}
	}
	ana, awa, omar, zoe := user("s-ana", "ana@example.com", "Ana"), user("s-awa", "awa@example.com", "Awa"),
		user("s-omar", "omar@example.com", "Omar"), user("s-zoe", "zoe@example.com", "Zoe")
	befriend(ana, awa)  // Ana sent it
	befriend(omar, ana) // Omar sent it: Ana is the higher or lower id either way
	if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: zoe.ID}); err != nil {
		t.Fatal(err) // pending: Zoe is not a friend yet
	}
	if err := q.UpsertLocation(ctx, store.UpsertLocationParams{UserID: awa.ID, Latitude: 14.69, Longitude: -17.44}); err != nil {
		t.Fatal(err)
	}
	tokens := newTestTokens(t)
	token, err := tokens.Issue(ana.ID)
	if err != nil {
		t.Fatal(err)
	}

	rec := getFriends(t, NewRouter(Deps{Tokens: tokens, Friends: q}), token)

	got := decodeBody[[]friendBody](t, rec)
	if rec.Code != http.StatusOK || len(got) != 2 {
		t.Fatalf("status %d, body %s; want Awa and Omar", rec.Code, rec.Body.String())
	}
	if got[0].Name != "Awa" || !strings.Contains(string(got[0].Location), `"latitude":"14.69"`) {
		t.Fatalf("first friend %+v; want Awa with her position", got[0])
	}
	if got[1].Name != "Omar" || string(got[1].Location) != "null" {
		t.Fatalf("second friend %+v; want Omar with a null location", got[1])
	}
}
