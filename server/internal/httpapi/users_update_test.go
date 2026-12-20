package httpapi

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/store"
)

// fakeProfiles answers UpdateUserProfile; the other accountStore methods
// come from fakeAccounts.
type fakeProfiles struct {
	fakeAccounts

	updated   store.User
	updateErr error
	gotUpdate *store.UpdateUserProfileParams
}

func (f *fakeProfiles) UpdateUserProfile(_ context.Context, p store.UpdateUserProfileParams) (store.User, error) {
	f.gotUpdate = &p
	return f.updated, f.updateErr
}

func putUser(t *testing.T, h http.Handler, token, body string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPut, "/api/users", strings.NewReader(body))
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestUpdateUserRequiresAccessToken(t *testing.T) {
	profiles := &fakeProfiles{}
	h, _ := newSearchRouter(t, profiles)

	rec := putUser(t, h, "", `{"name":"Ana"}`)

	if rec.Code != http.StatusUnauthorized || profiles.gotUpdate != nil {
		t.Fatalf("status %d, store called %v; want 401 and no update", rec.Code, profiles.gotUpdate != nil)
	}
}

func TestUpdateUserSavesTheTrimmedNameAndReturnsMe(t *testing.T) {
	profiles := &fakeProfiles{updated: store.User{
		ID: callerID, Name: "Stéphane B.", Email: "s@example.com", ProximityAlerts: true, ShareDay: true,
	}}
	h, token := newSearchRouter(t, profiles)

	rec := putUser(t, h, token, `{"name":"  Stéphane B.  "}`)

	want := meBody{ID: callerID, Name: "Stéphane B.", Email: "s@example.com", ProximityAlerts: true, ShareDay: true}
	if got := decodeBody[meBody](t, rec); rec.Code != http.StatusOK || got != want {
		t.Fatalf("status %d, body %+v; want 200 and %+v", rec.Code, got, want)
	}
	got := profiles.gotUpdate
	if got == nil || got.ID != callerID || got.Name == nil || *got.Name != "Stéphane B." {
		t.Fatalf("update params = %+v, want the caller and the trimmed name", got)
	}
	if rec.Header().Get("Cache-Control") != "no-store" {
		t.Fatalf("Cache-Control = %q, want no-store", rec.Header().Get("Cache-Control"))
	}
}

func TestUpdateUserLeavesMissingAndNullFieldsUnchanged(t *testing.T) {
	profiles := &fakeProfiles{updated: store.User{ID: callerID}}
	h, token := newSearchRouter(t, profiles)

	rec := putUser(t, h, token, `{"avatar":null,"share_day":false}`)

	got := profiles.gotUpdate
	if rec.Code != http.StatusOK || got == nil {
		t.Fatalf("status %d; want 200 and an update", rec.Code)
	}
	if got.Name != nil || got.AvatarUrl != nil || got.ProximityAlerts != nil {
		t.Fatalf("update params = %+v, want only share_day set", got)
	}
	if got.ShareDay == nil || *got.ShareDay {
		t.Fatalf("share_day = %v, want false", got.ShareDay)
	}
}

func TestUpdateUserCountsTheNameLimitInCharacters(t *testing.T) {
	profiles := &fakeProfiles{updated: store.User{ID: callerID}}
	h, token := newSearchRouter(t, profiles)

	rec := putUser(t, h, token, `{"name":"`+strings.Repeat("é", maxNameLength)+`"}`)

	if rec.Code != http.StatusOK {
		t.Fatalf("status %d; a 30-character accented name must be accepted", rec.Code)
	}
}

func TestUpdateUserRejectsInvalidValues(t *testing.T) {
	cases := map[string]string{
		"name too long":       `{"name":"` + strings.Repeat("a", maxNameLength+1) + `"}`,
		"blank name":          `{"name":"   "}`,
		"avatar not a URL":    `{"avatar":"not a url"}`,
		"avatar over http":    `{"avatar":"http://example.com/a.png"}`,
		"avatar without host": `{"avatar":"https:///a.png"}`,
		"avatar too long":     `{"avatar":"https://example.com/` + strings.Repeat("a", maxAvatarURLLength) + `"}`,
		"wrong type":          `{"share_day":"yes"}`,
		"not JSON":            `name=Ana`,
		"too large":           `{"name":"` + strings.Repeat("a", updateUserMaxBodyBytes) + `"}`,
	}
	for name, body := range cases {
		t.Run(name, func(t *testing.T) {
			profiles := &fakeProfiles{}
			h, token := newSearchRouter(t, profiles)

			rec := putUser(t, h, token, body)

			if rec.Code != http.StatusBadRequest || profiles.gotUpdate != nil {
				t.Fatalf("status %d, store called %v; want 400 and no update", rec.Code, profiles.gotUpdate != nil)
			}
			if decodeBody[errorResponse](t, rec).Error == "" {
				t.Fatal("want an error message")
			}
		})
	}
}

func TestUpdateUserAcceptsAnHTTPSAvatar(t *testing.T) {
	profiles := &fakeProfiles{updated: store.User{ID: callerID}}
	h, token := newSearchRouter(t, profiles)

	rec := putUser(t, h, token, `{"avatar":"https://lh3.googleusercontent.com/a/photo=s96"}`)

	got := profiles.gotUpdate
	if rec.Code != http.StatusOK || got == nil || got.AvatarUrl == nil {
		t.Fatalf("status %d, params %+v; want 200 and the avatar saved", rec.Code, got)
	}
}

func TestUpdateUserForADeletedUserIsUnauthorized(t *testing.T) {
	profiles := &fakeProfiles{updateErr: pgx.ErrNoRows}
	h, token := newSearchRouter(t, profiles)

	rec := putUser(t, h, token, `{"name":"Ana"}`)

	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("status %d, want 401", rec.Code)
	}
}

func TestUpdateUserHidesInternalErrors(t *testing.T) {
	profiles := &fakeProfiles{updateErr: errors.New("connection reset by db-host-1")}
	h, token := newSearchRouter(t, profiles)

	rec := putUser(t, h, token, `{"name":"Ana"}`)

	if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db-host-1") {
		t.Fatalf("status %d, body %q; want a generic 500", rec.Code, rec.Body.String())
	}
}

func TestUpdateUserAgainstTheDatabaseKeepsOtherFields(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_update_user")
	ctx := context.Background()
	avatar := "https://example.com/ana.png"
	ana, err := q.UpsertUserFromGoogle(ctx, store.UpsertUserFromGoogleParams{
		GoogleSub: "sub-ana", Email: "ana@example.com", Name: "Ana", AvatarUrl: &avatar,
	})
	if err != nil {
		t.Fatalf("seed: %v", err)
	}
	tokens := newTestTokens(t)
	token, err := tokens.Issue(ana.ID)
	if err != nil {
		t.Fatal(err)
	}
	h := NewRouter(Deps{Tokens: tokens, Accounts: q})

	rec := putUser(t, h, token, `{"name":"Ana D.","proximity_alerts":false}`)

	want := meBody{ID: ana.ID, Name: "Ana D.", Avatar: avatar, Email: "ana@example.com", ProximityAlerts: false, ShareDay: true}
	if got := decodeBody[meBody](t, rec); rec.Code != http.StatusOK || got != want {
		t.Fatalf("status %d, body %+v; want 200 and %+v", rec.Code, got, want)
	}
	if got := decodeBody[meBody](t, getMe(t, h, token)); got != want {
		t.Fatalf("GET /users/me = %+v after the update, want %+v", got, want)
	}
}
