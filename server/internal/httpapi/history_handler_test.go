package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/badStephane/kaquiz/server/internal/store"
)

type fakeHistory struct {
	shared    bool
	sharesErr error
	listErr   error
	rows      []store.ListDayStopsRow
	gotShares *store.FriendSharesDayParams
	gotList   *store.ListDayStopsParams
}

func (f *fakeHistory) FriendSharesDay(_ context.Context, arg store.FriendSharesDayParams) (bool, error) {
	f.gotShares = &arg
	return f.shared, f.sharesErr
}

func (f *fakeHistory) ListDayStops(_ context.Context, arg store.ListDayStopsParams) ([]store.ListDayStopsRow, error) {
	f.gotList = &arg
	return f.rows, f.listErr
}

var historyNow = time.Date(2026, 12, 22, 18, 0, 0, 0, time.UTC)

func newHistoryRouter(t *testing.T, history historyStore) (http.Handler, string) {
	t.Helper()
	tokens := newTestTokens(t)
	token, err := tokens.Issue(callerID)
	if err != nil {
		t.Fatalf("issue token: %v", err)
	}
	return NewRouter(Deps{Tokens: tokens, History: history, Now: func() time.Time { return historyNow }}), token
}

func getHistory(t *testing.T, h http.Handler, token, id string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/api/friends/"+id+"/history", nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestHistoryRequiresAccessToken(t *testing.T) {
	history := &fakeHistory{shared: true}
	h, _ := newHistoryRouter(t, history)

	rec := getHistory(t, h, "", "2")

	if rec.Code != http.StatusUnauthorized || history.gotShares != nil {
		t.Fatalf("status %d, queried %v; want 401 and no query", rec.Code, history.gotShares != nil)
	}
}

func TestHistoryRejectsInvalidIDs(t *testing.T) {
	h, token := newHistoryRouter(t, &fakeHistory{shared: true})

	for _, id := range []string{"abc", "0", "-3"} {
		if rec := getHistory(t, h, token, id); rec.Code != http.StatusBadRequest {
			t.Errorf("id %q: status %d, want 400", id, rec.Code)
		}
	}
}

func TestHistoryOfAStrangerIsNotFound(t *testing.T) {
	h, token := newHistoryRouter(t, &fakeHistory{sharesErr: pgx.ErrNoRows})

	rec := getHistory(t, h, token, "2")

	if rec.Code != http.StatusNotFound {
		t.Fatalf("status %d, want 404", rec.Code)
	}
}

func TestHistoryOfAFriendWhoDoesNotShare(t *testing.T) {
	history := &fakeHistory{shared: false}
	h, token := newHistoryRouter(t, history)

	rec := getHistory(t, h, token, "2")

	if rec.Code != http.StatusOK || rec.Body.String() != `{"shared":false,"stops":[]}`+"\n" {
		t.Fatalf("status %d, body %s; want 200 and no stops", rec.Code, rec.Body)
	}
	if history.gotList != nil {
		t.Fatal("listed the stops of a friend who does not share them")
	}
}

func TestHistoryAsksForTheLastDayAndLongStays(t *testing.T) {
	history := &fakeHistory{shared: true}
	h, token := newHistoryRouter(t, history)

	rec := getHistory(t, h, token, "2")

	want := store.ListDayStopsParams{UserID: 2, Since: historyNow.Add(-24 * time.Hour), MinStaySeconds: 300}
	if rec.Code != http.StatusOK || history.gotList == nil || *history.gotList != want {
		t.Fatalf("status %d, params %+v; want 200 and %+v", rec.Code, history.gotList, want)
	}
	if got := *history.gotShares; got != (store.FriendSharesDayParams{UserID: callerID, FriendID: 2}) {
		t.Fatalf("sharing checked with %+v", got)
	}
	if rec.Header().Get("Cache-Control") != "no-store" {
		t.Fatal("history may be cached")
	}
	if body := decodeBody[dayResponse](t, rec); !body.Shared || body.Stops == nil || len(body.Stops) != 0 {
		t.Fatalf("body %+v; want shared with an empty list", body)
	}
}

func TestHistoryLeavesLeftAtEmptyOnlyWhereTheFriendIsNow(t *testing.T) {
	at := func(d time.Duration) time.Time { return historyNow.Add(-d) }
	cases := []struct {
		name     string
		lastSeen time.Duration
		wantLeft string
	}{
		{"seen a minute ago", time.Minute, ""},
		{"seen an hour ago", time.Hour, at(time.Hour).Format(time.RFC3339Nano)},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			history := &fakeHistory{shared: true, rows: []store.ListDayStopsRow{
				{Latitude: 14.69, Longitude: -17.44, ArrivedAt: at(2 * time.Hour), LastSeenAt: at(c.lastSeen)},
				{Latitude: 14.70, Longitude: -17.45, ArrivedAt: at(5 * time.Hour), LastSeenAt: at(3 * time.Hour)},
			}}
			h, token := newHistoryRouter(t, history)

			body := decodeBody[dayResponse](t, getHistory(t, h, token, "2"))

			if len(body.Stops) != 2 {
				t.Fatalf("got %d stops, want 2", len(body.Stops))
			}
			current, earlier := body.Stops[0], body.Stops[1]
			if current.LeftAt != c.wantLeft || !current.ArrivedAt.Equal(at(2*time.Hour)) {
				t.Errorf("newest stop %+v; want left_at %q", current, c.wantLeft)
			}
			if earlier.LeftAt != at(3*time.Hour).Format(time.RFC3339Nano) || earlier.Latitude != 14.70 {
				t.Errorf("earlier stop %+v", earlier)
			}
		})
	}
}

func TestHistoryHidesDatabaseErrors(t *testing.T) {
	for name, history := range map[string]*fakeHistory{
		"sharing": {sharesErr: errors.New("boom")},
		"stops":   {shared: true, listErr: errors.New("boom")},
	} {
		t.Run(name, func(t *testing.T) {
			h, token := newHistoryRouter(t, history)

			rec := getHistory(t, h, token, "2")

			if rec.Code != http.StatusInternalServerError || rec.Body.String() != `{"error":"internal server error"}`+"\n" {
				t.Fatalf("status %d, body %s; want a generic 500", rec.Code, rec.Body)
			}
		})
	}
}

// moveStops rewrites the user's stops, as if the points had been sent
// earlier.
func moveStops(t *testing.T, pool *pgxpool.Pool, user int64, set string) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), "UPDATE day_stops SET "+set+" WHERE user_id = $1", user); err != nil {
		t.Fatal(err)
	}
}

func countStops(t *testing.T, pool *pgxpool.Pool, user int64) int {
	t.Helper()
	var n int
	if err := pool.QueryRow(context.Background(), "SELECT count(*) FROM day_stops WHERE user_id = $1", user).Scan(&n); err != nil {
		t.Fatal(err)
	}
	return n
}

func postAt(t *testing.T, h http.Handler, token string, lat, lng float64) {
	t.Helper()
	if rec := postLocation(t, h, token, fmt.Sprintf(`{"latitude":%v,"longitude":%v}`, lat, lng)); rec.Code != http.StatusOK {
		t.Fatalf("post location: %d %s", rec.Code, rec.Body)
	}
}

func TestDayHistoryWithTheDatabase(t *testing.T) {
	q, pool := newTestDB(t, "kaquiz_http_history")
	users, tokens, h := befriend(t, q, "ana", "awa", "omar")
	ana, awa, omar := users[0], users[1], users[2]
	anaToken, awaToken := tokens[0], tokens[1]
	if n, err := q.DeleteFriendship(context.Background(), store.DeleteFriendshipParams{UserID: ana.ID, FriendID: omar.ID}); err != nil || n != 1 {
		t.Fatalf("unfriend omar: %d, %v", n, err)
	}

	// Home: two points about 45 m apart make one stop, here 30 minutes long.
	postAt(t, h, awaToken, 14.6928, -17.4467)
	postAt(t, h, awaToken, 14.6932, -17.4467)
	if n := countStops(t, pool, awa.ID); n != 1 {
		t.Fatalf("%d stops after two close points, want 1", n)
	}
	moveStops(t, pool, awa.ID, "arrived_at = arrived_at - interval '3 hours', last_seen_at = last_seen_at - interval '150 minutes'")

	// On the way (1 km on), then at work (1 km further).
	postAt(t, h, awaToken, 14.7018, -17.4467)
	postAt(t, h, awaToken, 14.7108, -17.4467)

	rec := getHistory(t, h, anaToken, fmt.Sprint(awa.ID))
	body := decodeBody[dayResponse](t, rec)
	if rec.Code != http.StatusOK || !body.Shared || len(body.Stops) != 2 {
		t.Fatalf("status %d, body %+v; want work and home, not the way", rec.Code, body)
	}
	work, home := body.Stops[0], body.Stops[1]
	if work.Latitude != 14.7108 || work.LeftAt != "" {
		t.Errorf("current stop %+v; want work, with no left_at", work)
	}
	if home.Latitude != 14.6928 || home.LeftAt == "" || time.Since(home.ArrivedAt) < 179*time.Minute {
		t.Errorf("first stop %+v; want home, arrived 3 h ago, left", home)
	}

	// Neither a former friend nor the caller is a friend.
	for _, id := range []int64{omar.ID, ana.ID} {
		if rec := getHistory(t, h, anaToken, fmt.Sprint(id)); rec.Code != http.StatusNotFound {
			t.Errorf("history of %d: status %d, want 404", id, rec.Code)
		}
	}

	// A day later, the old stops are gone from the list, then from the table.
	moveStops(t, pool, awa.ID, "arrived_at = arrived_at - interval '1 day', last_seen_at = last_seen_at - interval '1 day'")
	if body := decodeBody[dayResponse](t, getHistory(t, h, anaToken, fmt.Sprint(awa.ID))); len(body.Stops) != 0 {
		t.Fatalf("%d stops older than a day listed", len(body.Stops))
	}
	postAt(t, h, awaToken, 14.7108, -17.4467)
	if n := countStops(t, pool, awa.ID); n != 1 {
		t.Fatalf("%d stops kept, want only the current one", n)
	}

	// Turning share_day off erases the day and records nothing more.
	off := false
	if _, err := q.UpdateUserProfile(context.Background(), store.UpdateUserProfileParams{ID: awa.ID, ShareDay: &off}); err != nil {
		t.Fatal(err)
	}
	if n := countStops(t, pool, awa.ID); n != 0 {
		t.Fatalf("%d stops left after share_day was turned off", n)
	}
	postAt(t, h, awaToken, 14.7200, -17.4467)
	if n := countStops(t, pool, awa.ID); n != 0 {
		t.Fatalf("%d stops recorded with share_day off", n)
	}
	rec = getHistory(t, h, anaToken, fmt.Sprint(awa.ID))
	if body := decodeBody[dayResponse](t, rec); rec.Code != http.StatusOK || body.Shared || len(body.Stops) != 0 {
		t.Fatalf("status %d, body %+v; want shared false", rec.Code, body)
	}
}
