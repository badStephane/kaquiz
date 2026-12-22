package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/store"
)

type fakePings struct {
	areFriends bool
	sendErr    error
	listErr    error
	rows       []store.ListPingsRow
	gotFriends *store.AreFriendsParams
	gotSend    *store.SendPingParams
	gotList    *store.ListPingsParams
}

func (f *fakePings) AreFriends(_ context.Context, arg store.AreFriendsParams) (bool, error) {
	f.gotFriends = &arg
	return f.areFriends, nil
}

func (f *fakePings) SendPing(_ context.Context, arg store.SendPingParams) (int64, error) {
	f.gotSend = &arg
	return 1, f.sendErr
}

func (f *fakePings) ListPings(_ context.Context, arg store.ListPingsParams) ([]store.ListPingsRow, error) {
	f.gotList = &arg
	return f.rows, f.listErr
}

var pingsNow = time.Date(2026, 12, 22, 10, 0, 0, 0, time.UTC)

func newPingsRouter(t *testing.T, pings pingStore) (http.Handler, string) {
	t.Helper()
	tokens := newTestTokens(t)
	token, err := tokens.Issue(callerID)
	if err != nil {
		t.Fatalf("issue token: %v", err)
	}
	return NewRouter(Deps{Tokens: tokens, Pings: pings, Now: func() time.Time { return pingsNow }}), token
}

func sendPing(t *testing.T, h http.Handler, token, id string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/api/pings/"+id, nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func listPings(t *testing.T, h http.Handler, token, query string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/api/pings"+query, nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestPingsRequireAccessToken(t *testing.T) {
	pings := &fakePings{areFriends: true}
	h, _ := newPingsRouter(t, pings)

	sent := sendPing(t, h, "", "3")
	listed := listPings(t, h, "", "")

	if sent.Code != http.StatusUnauthorized || listed.Code != http.StatusUnauthorized {
		t.Fatalf("statuses %d and %d; want 401 for both", sent.Code, listed.Code)
	}
	if pings.gotSend != nil || pings.gotList != nil {
		t.Fatal("a query ran without a token")
	}
}

func TestSendPingWavesAtAFriend(t *testing.T) {
	pings := &fakePings{areFriends: true}
	h, token := newPingsRouter(t, pings)

	rec := sendPing(t, h, token, "3")

	if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != "{}" {
		t.Fatalf("status %d, body %q; want 200 and {}", rec.Code, rec.Body.String())
	}
	want := store.SendPingParams{SenderID: callerID, RecipientID: 3}
	if pings.gotSend == nil || *pings.gotSend != want {
		t.Fatalf("sent %+v, want %+v", pings.gotSend, want)
	}
}

func TestSendPingAnswers404WhenNotFriends(t *testing.T) {
	pings := &fakePings{areFriends: false}
	h, token := newPingsRouter(t, pings)

	rec := sendPing(t, h, token, "3")

	if rec.Code != http.StatusNotFound || pings.gotSend != nil {
		t.Fatalf("status %d, sent %v; want 404 and no ping", rec.Code, pings.gotSend != nil)
	}
}

func TestSendPingAnswers429WithinAMinute(t *testing.T) {
	h, token := newPingsRouter(t, &fakePings{areFriends: true, sendErr: pgx.ErrNoRows})

	rec := sendPing(t, h, token, "3")

	if rec.Code != http.StatusTooManyRequests || rec.Header().Get("Retry-After") != "60" {
		t.Fatalf("status %d, Retry-After %q; want 429 and 60", rec.Code, rec.Header().Get("Retry-After"))
	}
}

func TestSendPingRejectsAnInvalidID(t *testing.T) {
	for _, id := range []string{"abc", "0", "-1"} {
		t.Run(id, func(t *testing.T) {
			pings := &fakePings{areFriends: true}
			h, token := newPingsRouter(t, pings)

			rec := sendPing(t, h, token, id)

			if rec.Code != http.StatusBadRequest || pings.gotFriends != nil {
				t.Fatalf("status %d; want 400 and no query", rec.Code)
			}
		})
	}
}

func TestSendPingHidesInternalErrors(t *testing.T) {
	h, token := newPingsRouter(t, &fakePings{areFriends: true, sendErr: errors.New("db-host-1 down")})

	rec := sendPing(t, h, token, "3")

	if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db-host-1") {
		t.Fatalf("status %d, body %q; want a generic 500", rec.Code, rec.Body.String())
	}
}

func TestListPingsDefaultsToTheLastTenMinutes(t *testing.T) {
	avatar := "https://example.com/a.png"
	pings := &fakePings{rows: []store.ListPingsRow{
		{ID: 9, CreatedAt: pingsNow.Add(-time.Minute), SenderID: 3, SenderName: "Awa", SenderAvatarUrl: &avatar},
	}}
	h, token := newPingsRouter(t, pings)

	rec := listPings(t, h, token, "")

	if rec.Code != http.StatusOK {
		t.Fatalf("status %d, want 200", rec.Code)
	}
	want := store.ListPingsParams{RecipientID: callerID, Since: pingsNow.Add(-10 * time.Minute)}
	if pings.gotList == nil || *pings.gotList != want {
		t.Fatalf("listed %+v, want %+v", pings.gotList, want)
	}
	body := decodeBody[[]pingResponse](t, rec)
	if len(body) != 1 || body[0].ID != 9 || body[0].Sender != (userSummary{ID: 3, Name: "Awa", Avatar: avatar}) {
		t.Fatalf("body %+v", body)
	}
}

func TestListPingsUsesSince(t *testing.T) {
	pings := &fakePings{}
	h, token := newPingsRouter(t, pings)

	rec := listPings(t, h, token, "?since=2026-12-22T09:59:30.5Z")

	if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != "[]" {
		t.Fatalf("status %d, body %q; want 200 and []", rec.Code, rec.Body.String())
	}
	if want := time.Date(2026, 12, 22, 9, 59, 30, 5e8, time.UTC); !pings.gotList.Since.Equal(want) {
		t.Fatalf("since %v, want %v", pings.gotList.Since, want)
	}
}

func TestListPingsRejectsAMalformedSince(t *testing.T) {
	pings := &fakePings{}
	h, token := newPingsRouter(t, pings)

	rec := listPings(t, h, token, "?since=yesterday")

	if rec.Code != http.StatusBadRequest || pings.gotList != nil {
		t.Fatalf("status %d; want 400 and no query", rec.Code)
	}
}

func TestListPingsHidesInternalErrors(t *testing.T) {
	h, token := newPingsRouter(t, &fakePings{listErr: errors.New("db-host-1 down")})

	rec := listPings(t, h, token, "")

	if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db-host-1") {
		t.Fatalf("status %d, body %q; want a generic 500", rec.Code, rec.Body.String())
	}
}

// befriend makes users from names and friends of the first, and returns
// them with a token each.
func befriend(t *testing.T, q *store.Queries, names ...string) ([]store.User, []string, http.Handler) {
	t.Helper()
	ctx := context.Background()
	tokens := newTestTokens(t)
	var users []store.User
	var userTokens []string
	for _, name := range names {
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
		users = append(users, u)
		userTokens = append(userTokens, token)
	}
	for _, friend := range users[1:] {
		if _, err := q.CreateInvite(ctx, store.CreateInviteParams{SenderID: users[0].ID, RecipientID: friend.ID}); err != nil {
			t.Fatal(err)
		}
		if n, err := q.AcceptInvite(ctx, store.AcceptInviteParams{SenderID: users[0].ID, RecipientID: friend.ID}); err != nil || n != 1 {
			t.Fatalf("accept: %d, %v", n, err)
		}
	}
	return users, userTokens, NewRouter(Deps{Tokens: tokens, Pings: q, History: q, Locations: q})
}

func TestPingsAgainstTheDatabase(t *testing.T) {
	q, pool := newTestDB(t, "kaquiz_http_pings")
	ctx := context.Background()
	users, tokens, h := befriend(t, q, "ana", "awa")
	ana, awa := users[0], users[1]
	anaToken, awaToken := tokens[0], tokens[1]
	omar, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: "s-omar", Email: "omar@example.com", Name: "omar",
	})
	if err != nil {
		t.Fatal(err)
	}

	if rec := sendPing(t, h, anaToken, fmt.Sprint(omar.ID)); rec.Code != http.StatusNotFound {
		t.Fatalf("ping to a stranger: %d, want 404", rec.Code)
	}
	if rec := sendPing(t, h, anaToken, fmt.Sprint(ana.ID)); rec.Code != http.StatusNotFound {
		t.Fatalf("ping to oneself: %d, want 404", rec.Code)
	}
	if rec := sendPing(t, h, anaToken, fmt.Sprint(awa.ID)); rec.Code != http.StatusOK {
		t.Fatalf("first ping: %d, want 200", rec.Code)
	}
	if rec := sendPing(t, h, anaToken, fmt.Sprint(awa.ID)); rec.Code != http.StatusTooManyRequests {
		t.Fatalf("second ping: %d, want 429", rec.Code)
	}

	got := decodeBody[[]pingResponse](t, listPings(t, h, awaToken, ""))
	if len(got) != 1 || got[0].Sender.ID != ana.ID || got[0].Sender.Name != "ana" {
		t.Fatalf("Awa's pings %+v; want one from Ana", got)
	}
	if mine := decodeBody[[]pingResponse](t, listPings(t, h, anaToken, "")); len(mine) != 0 {
		t.Fatalf("Ana's pings %+v; want none", mine)
	}

	// A minute later, Ana may wave again.
	if _, err := pool.Exec(ctx, `UPDATE ping_limits SET last_sent_at = now() - interval '61 seconds'`); err != nil {
		t.Fatal(err)
	}
	if rec := sendPing(t, h, anaToken, fmt.Sprint(awa.ID)); rec.Code != http.StatusOK {
		t.Fatalf("ping a minute later: %d, want 200", rec.Code)
	}
	got = decodeBody[[]pingResponse](t, listPings(t, h, awaToken, ""))
	if len(got) != 2 || !got[0].CreatedAt.After(got[1].CreatedAt) {
		t.Fatalf("Awa's pings %+v; want two, newest first", got)
	}
	since := got[1].CreatedAt.Format(time.RFC3339Nano)
	if newer := decodeBody[[]pingResponse](t, listPings(t, h, awaToken, "?since="+since)); len(newer) != 1 {
		t.Fatalf("pings since the first %+v; want only the second", newer)
	}

	// Pings from someone who is no longer a friend are not shown.
	if _, err := q.DeleteFriendship(ctx, store.DeleteFriendshipParams{UserID: ana.ID, FriendID: awa.ID}); err != nil {
		t.Fatal(err)
	}
	if got := decodeBody[[]pingResponse](t, listPings(t, h, awaToken, "")); len(got) != 0 {
		t.Fatalf("Awa's pings after unfriending %+v; want none", got)
	}
}

func TestConcurrentPingsPassOnceAMinute(t *testing.T) {
	q, _ := newTestDB(t, "kaquiz_http_pings_race")
	users, tokens, h := befriend(t, q, "ana", "awa")

	const attempts = 10
	codes := make(chan int, attempts)
	var wg sync.WaitGroup
	for range attempts {
		wg.Add(1)
		go func() {
			defer wg.Done()
			codes <- sendPing(t, h, tokens[0], fmt.Sprint(users[1].ID)).Code
		}()
	}
	wg.Wait()
	close(codes)

	counts := map[int]int{}
	for code := range codes {
		counts[code]++
	}
	if counts[http.StatusOK] != 1 || counts[http.StatusTooManyRequests] != attempts-1 {
		t.Fatalf("statuses %v; want one 200 and the rest 429", counts)
	}
}
