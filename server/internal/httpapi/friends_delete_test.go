package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/badStephane/kaquiz/server/internal/store"
)

func deleteFriend(t *testing.T, h http.Handler, token, id string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodDelete, "/api/friends/"+id, nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestDeleteFriendRequiresAccessToken(t *testing.T) {
	friends := &fakeFriends{deleted: 1}
	h, _ := newFriendsRouter(t, friends)

	rec := deleteFriend(t, h, "", "3")

	if rec.Code != http.StatusUnauthorized || friends.gotDelete != nil {
		t.Fatalf("status %d, deleted %v; want 401 and no query", rec.Code, friends.gotDelete != nil)
	}
}

func TestDeleteFriendRemovesTheCallersFriendship(t *testing.T) {
	friends := &fakeFriends{deleted: 1}
	h, token := newFriendsRouter(t, friends)

	rec := deleteFriend(t, h, token, "3")

	if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != "{}" {
		t.Fatalf("status %d, body %q; want 200 and {}", rec.Code, rec.Body.String())
	}
	want := store.DeleteFriendshipParams{UserID: callerID, FriendID: 3}
	if friends.gotDelete == nil || *friends.gotDelete != want {
		t.Fatalf("deleted %+v, want %+v", friends.gotDelete, want)
	}
}

func TestDeleteFriendAnswers404WhenNotFriends(t *testing.T) {
	h, token := newFriendsRouter(t, &fakeFriends{deleted: 0})

	rec := deleteFriend(t, h, token, "3")

	if rec.Code != http.StatusNotFound || !strings.Contains(rec.Body.String(), "friend not found") {
		t.Fatalf("status %d, body %q; want 404 friend not found", rec.Code, rec.Body.String())
	}
}

func TestDeleteFriendRejectsAnInvalidID(t *testing.T) {
	for _, id := range []string{"abc", "0", "-1", "1.5", "9223372036854775808"} {
		t.Run(id, func(t *testing.T) {
			friends := &fakeFriends{deleted: 1}
			h, token := newFriendsRouter(t, friends)

			rec := deleteFriend(t, h, token, id)

			if rec.Code != http.StatusBadRequest || friends.gotDelete != nil {
				t.Fatalf("status %d, deleted %v; want 400 and no query", rec.Code, friends.gotDelete != nil)
			}
			if !strings.Contains(rec.Body.String(), `"id must be a positive integer"`) {
				t.Fatalf("body %q; want it to name the id parameter", rec.Body.String())
			}
		})
	}
}

func TestDeleteFriendHidesInternalErrors(t *testing.T) {
	h, token := newFriendsRouter(t, &fakeFriends{err: errors.New("connection reset by db-host-1")})

	rec := deleteFriend(t, h, token, "3")

	if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db-host-1") {
		t.Fatalf("status %d, body %q; want a generic 500", rec.Code, rec.Body.String())
	}
}

func TestDeleteFriendAgainstTheDatabase(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_friends_delete")
	ctx := context.Background()
	tokens := newTestTokens(t)
	h := NewRouter(Deps{Tokens: tokens, Friends: q})
	signUp := func(name string) (store.User, string) {
		u, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
			GoogleSub: "s-" + name, Email: name + "@example.com", Name: name,
		})
		if err != nil {
			t.Fatalf("seed %s: %v", name, err)
		}
		token, err := tokens.Issue(u.ID)
		if err != nil {
			t.Fatal(err)
		}
		return u, token
	}
	ana, anaToken := signUp("ana")
	awa, awaToken := signUp("awa")
	omar, _ := signUp("omar")
	for _, friend := range []store.User{awa, omar} {
		if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: ana.ID, RecipientID: friend.ID}); err != nil {
			t.Fatal(err)
		}
		if n, err := q.AcceptInvite(ctx, store.AcceptInviteParams{SenderID: ana.ID, RecipientID: friend.ID}); err != nil || n != 1 {
			t.Fatalf("accept: %d, %v", n, err)
		}
	}

	// Awa received the invite: either side may delete.
	first := deleteFriend(t, h, awaToken, fmt.Sprint(ana.ID))
	again := deleteFriend(t, h, anaToken, fmt.Sprint(awa.ID))

	if first.Code != http.StatusOK || again.Code != http.StatusNotFound {
		t.Fatalf("statuses %d then %d; want 200 then 404", first.Code, again.Code)
	}
	if left := decodeBody[[]friendBody](t, getFriends(t, h, awaToken)); len(left) != 0 {
		t.Fatalf("Awa's friends %+v; want none", left)
	}
	if left := decodeBody[[]friendBody](t, getFriends(t, h, anaToken)); len(left) != 1 || left[0].ID != omar.ID {
		t.Fatalf("Ana's friends %+v; want only Omar", left)
	}
}
