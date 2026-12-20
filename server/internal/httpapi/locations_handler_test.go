package httpapi

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5/pgconn"

	"github.com/badStephane/kaquiz/server/internal/store"
)

type fakeLocations struct {
	err error
	got *store.UpsertLocationParams
}

func (f *fakeLocations) UpsertLocation(_ context.Context, p store.UpsertLocationParams) error {
	f.got = &p
	return f.err
}

func newLocationsRouter(t *testing.T, locations locationStore) (http.Handler, string) {
	t.Helper()
	tokens := newTestTokens(t)
	token, err := tokens.Issue(callerID)
	if err != nil {
		t.Fatalf("issue token: %v", err)
	}
	return NewRouter(Deps{Tokens: tokens, Locations: locations}), token
}

func postLocation(t *testing.T, h http.Handler, token, body string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/api/locations", strings.NewReader(body))
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestPostLocationRequiresAccessToken(t *testing.T) {
	locations := &fakeLocations{}
	h, _ := newLocationsRouter(t, locations)

	rec := postLocation(t, h, "", `{"latitude":14.69,"longitude":-17.44}`)

	if rec.Code != http.StatusUnauthorized || locations.got != nil {
		t.Fatalf("status %d, stored %v; want 401 and nothing stored", rec.Code, locations.got != nil)
	}
}

func TestPostLocationStoresTheCallersPosition(t *testing.T) {
	locations := &fakeLocations{}
	h, token := newLocationsRouter(t, locations)

	rec := postLocation(t, h, token, `{"latitude":14.6928,"longitude":-17.4467}`)

	if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != "{}" {
		t.Fatalf("status %d, body %q; want 200 and {}", rec.Code, rec.Body.String())
	}
	want := store.UpsertLocationParams{UserID: callerID, Latitude: 14.6928, Longitude: -17.4467}
	if locations.got == nil || *locations.got != want {
		t.Fatalf("stored %+v, want %+v", locations.got, want)
	}
}

func TestPostLocationAcceptsTheEdgesOfTheRanges(t *testing.T) {
	for _, body := range []string{
		`{"latitude":90,"longitude":180}`,
		`{"latitude":-90,"longitude":-180}`,
		`{"latitude":0,"longitude":0}`,
	} {
		locations := &fakeLocations{}
		h, token := newLocationsRouter(t, locations)

		if rec := postLocation(t, h, token, body); rec.Code != http.StatusOK {
			t.Fatalf("%s: status %d, want 200", body, rec.Code)
		}
	}
}

func TestPostLocationRejectsInvalidPositions(t *testing.T) {
	cases := map[string]string{
		"latitude too high":  `{"latitude":90.0001,"longitude":0}`,
		"latitude too low":   `{"latitude":-91,"longitude":0}`,
		"longitude too high": `{"latitude":0,"longitude":180.5}`,
		"longitude too low":  `{"latitude":0,"longitude":-181}`,
		"missing latitude":   `{"longitude":0}`,
		"missing longitude":  `{"latitude":0}`,
		"null latitude":      `{"latitude":null,"longitude":0}`,
		"string number":      `{"latitude":"14.69","longitude":"-17.44"}`,
		"not JSON":           `latitude=14`,
		"too large":          `{"latitude":0,"longitude":0,"pad":"` + strings.Repeat("a", locationMaxBodyBytes) + `"}`,
	}
	for name, body := range cases {
		t.Run(name, func(t *testing.T) {
			locations := &fakeLocations{}
			h, token := newLocationsRouter(t, locations)

			rec := postLocation(t, h, token, body)

			if rec.Code != http.StatusBadRequest || locations.got != nil {
				t.Fatalf("status %d, stored %v; want 400 and nothing stored", rec.Code, locations.got != nil)
			}
			if decodeBody[errorResponse](t, rec).Error == "" {
				t.Fatal("want an error message")
			}
		})
	}
}

func TestPostLocationForADeletedUserIsUnauthorized(t *testing.T) {
	locations := &fakeLocations{err: &pgconn.PgError{Code: "23503", ConstraintName: constraintLocationUser}}
	h, token := newLocationsRouter(t, locations)

	rec := postLocation(t, h, token, `{"latitude":1,"longitude":2}`)

	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("status %d, want 401", rec.Code)
	}
}

func TestPostLocationHidesInternalErrors(t *testing.T) {
	locations := &fakeLocations{err: errors.New("connection reset by db-host-1")}
	h, token := newLocationsRouter(t, locations)

	rec := postLocation(t, h, token, `{"latitude":1,"longitude":2}`)

	if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db-host-1") {
		t.Fatalf("status %d, body %q; want a generic 500", rec.Code, rec.Body.String())
	}
}

func TestPostLocationAgainstTheDatabaseKeepsOnlyTheLastPosition(t *testing.T) {
	q, pool := newTestDB(t, "kaquiz_http_locations")
	ctx := context.Background()
	ana, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: "sub-ana", Email: "ana@example.com", Name: "Ana",
	})
	if err != nil {
		t.Fatalf("seed: %v", err)
	}
	tokens := newTestTokens(t)
	token, err := tokens.Issue(ana.ID)
	if err != nil {
		t.Fatal(err)
	}
	h := NewRouter(Deps{Tokens: tokens, Locations: q})

	for _, body := range []string{`{"latitude":14.69,"longitude":-17.44}`, `{"latitude":14.70,"longitude":-17.45}`} {
		if rec := postLocation(t, h, token, body); rec.Code != http.StatusOK {
			t.Fatalf("status %d, body %q; want 200", rec.Code, rec.Body.String())
		}
	}

	var count int
	var lat, lng float64
	if err := pool.QueryRow(ctx, `SELECT count(*), max(latitude), max(longitude) FROM locations WHERE user_id = $1`, ana.ID).Scan(&count, &lat, &lng); err != nil {
		t.Fatal(err)
	}
	if count != 1 || lat != 14.70 || lng != -17.45 {
		t.Fatalf("rows=%d last=(%v,%v); want one row at (14.70,-17.45)", count, lat, lng)
	}
}

func TestPostLocationAgainstTheDatabaseForADeletedUserIsUnauthorized(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_locations_gone")
	tokens := newTestTokens(t)
	token, err := tokens.Issue(999_999)
	if err != nil {
		t.Fatal(err)
	}

	rec := postLocation(t, NewRouter(Deps{Tokens: tokens, Locations: q}), token, `{"latitude":1,"longitude":2}`)

	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("status %d, want 401", rec.Code)
	}
}
