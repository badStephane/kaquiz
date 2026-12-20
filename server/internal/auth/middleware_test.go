package auth

import (
	"net/http"
	"net/http/httptest"
	"strconv"
	"testing"
)

// echoUserID answers with the authenticated user's id.
var echoUserID = http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
	id, ok := UserID(r.Context())
	if !ok {
		http.Error(w, "no user in context", http.StatusInternalServerError)
		return
	}
	_, _ = w.Write([]byte(strconv.FormatInt(id, 10)))
})

func serveWithHeader(t *testing.T, header string) *httptest.ResponseRecorder {
	t.Helper()
	issuer := newTestIssuer(t)
	req := httptest.NewRequest(http.MethodGet, "/friends", nil)
	if header != "" {
		req.Header.Set("authorization", header)
	}
	rec := httptest.NewRecorder()
	RequireUser(issuer)(echoUserID).ServeHTTP(rec, req)
	return rec
}

func TestRequireUserAcceptsBearerAndRawToken(t *testing.T) {
	token, err := newTestIssuer(t).Issue(7)
	if err != nil {
		t.Fatalf("issue: %v", err)
	}

	for _, header := range []string{"Bearer " + token, "bearer " + token, token} {
		rec := serveWithHeader(t, header)

		if rec.Code != http.StatusOK || rec.Body.String() != "7" {
			t.Errorf("header %.12q…: got %d %q", header, rec.Code, rec.Body.String())
		}
	}
}

func TestRequireUserRejectsMissingOrInvalidToken(t *testing.T) {
	token, err := newTestIssuer(t).Issue(7)
	if err != nil {
		t.Fatalf("issue: %v", err)
	}

	for _, header := range []string{"", "Bearer ", "Bearer not-a-jwt", "Basic " + token} {
		rec := serveWithHeader(t, header)

		if rec.Code != http.StatusUnauthorized {
			t.Errorf("header %.12q…: want 401, got %d", header, rec.Code)
		}
		if got := rec.Header().Get("WWW-Authenticate"); got != "Bearer" {
			t.Errorf("header %.12q…: WWW-Authenticate = %q", header, got)
		}
		if got := rec.Header().Get("Content-Type"); got != "application/json" {
			t.Errorf("header %.12q…: Content-Type = %q", header, got)
		}
	}
}

func TestUserIDIsAbsentWithoutMiddleware(t *testing.T) {
	req := httptest.NewRequest(http.MethodGet, "/", nil)

	if _, ok := UserID(req.Context()); ok {
		t.Fatal("want no user id")
	}
	if id, ok := UserID(WithUserID(req.Context(), 3)); !ok || id != 3 {
		t.Fatalf("WithUserID: got %d %v", id, ok)
	}
}
