package httpapi

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgconn"

	"github.com/badStephane/kaquiz/server/internal/store"
)

type fakeInvites struct {
	createErr error
	created   *store.CreateInviteParams

	incoming []store.ListIncomingInvitesRow
	outgoing []store.ListOutgoingInvitesRow
	listErr  error
	listedID *int64

	rows     int64
	rowsErr  error
	accepted *store.AcceptInviteParams
	declined *store.DeclineInviteParams

	calls int
}

func (f *fakeInvites) CreateInvite(_ context.Context, p store.CreateInviteParams) (store.Invite, error) {
	f.calls++
	f.created = &p
	return store.Invite{ID: 1, SenderID: p.SenderID, RecipientID: p.RecipientID}, f.createErr
}

func (f *fakeInvites) ListIncomingInvites(_ context.Context, userID int64) ([]store.ListIncomingInvitesRow, error) {
	f.calls++
	f.listedID = &userID
	return f.incoming, f.listErr
}

func (f *fakeInvites) ListOutgoingInvites(_ context.Context, _ int64) ([]store.ListOutgoingInvitesRow, error) {
	f.calls++
	return f.outgoing, f.listErr
}

func (f *fakeInvites) AcceptInvite(_ context.Context, p store.AcceptInviteParams) (int64, error) {
	f.calls++
	f.accepted = &p
	return f.rows, f.rowsErr
}

func (f *fakeInvites) DeclineInvite(_ context.Context, p store.DeclineInviteParams) (int64, error) {
	f.calls++
	f.declined = &p
	return f.rows, f.rowsErr
}

type summaryBody struct {
	ID     int64  `json:"id"`
	Name   string `json:"name"`
	Avatar string `json:"avatar"`
}

type invitesBody struct {
	Incoming []struct {
		ID        int64       `json:"id"`
		Sender    summaryBody `json:"sender"`
		CreatedAt time.Time   `json:"created_at"`
	} `json:"incoming"`
	Outgoing []struct {
		ID        int64       `json:"id"`
		Recipient summaryBody `json:"recipient"`
		CreatedAt time.Time   `json:"created_at"`
	} `json:"outgoing"`
}

func newInvitesRouter(t *testing.T, invites inviteStore, as int64) (http.Handler, string) {
	t.Helper()
	tokens := newTestTokens(t)
	token, err := tokens.Issue(as)
	if err != nil {
		t.Fatalf("issue token: %v", err)
	}
	return NewRouter(Deps{Tokens: tokens, Invites: invites}), token
}

func call(t *testing.T, h http.Handler, method, path, token string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(method, path, nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func pgError(code, constraint string) error {
	return &pgconn.PgError{Code: code, ConstraintName: constraint}
}

var inviteRoutes = []struct{ method, prefix, suffix string }{
	{http.MethodPost, "/api/invites/", ""},
	{http.MethodGet, "/api/invites/", ""},
	{http.MethodPost, "/api/invites/", "/accept"},
	{http.MethodPost, "/api/invites/", "/decline"},
}

func TestInviteRoutesRequireAccessToken(t *testing.T) {
	for _, route := range inviteRoutes {
		invites := &fakeInvites{}
		h, _ := newInvitesRouter(t, invites, callerID)

		rec := call(t, h, route.method, route.prefix+"7"+route.suffix, "")

		if rec.Code != http.StatusUnauthorized {
			t.Errorf("%s %s: status = %d, want 401", route.method, route.suffix, rec.Code)
		}
		if invites.calls != 0 {
			t.Errorf("%s %s: the database must not be queried", route.method, route.suffix)
		}
	}
}

func TestInviteRoutesRejectInvalidUserIDs(t *testing.T) {
	for _, route := range inviteRoutes {
		for _, id := range []string{"abc", "0", "-3", "1.5", "99999999999999999999"} {
			invites := &fakeInvites{}
			h, token := newInvitesRouter(t, invites, callerID)

			rec := call(t, h, route.method, route.prefix+id+route.suffix, token)

			if rec.Code != http.StatusBadRequest {
				t.Errorf("%s %s with %q: status = %d, want 400", route.method, route.suffix, id, rec.Code)
			}
			if invites.calls != 0 {
				t.Errorf("%s %s with %q: the database must not be queried", route.method, route.suffix, id)
			}
		}
	}
}

func TestSendInviteCreatesItFromTheCaller(t *testing.T) {
	invites := &fakeInvites{}
	h, token := newInvitesRouter(t, invites, callerID)

	rec := call(t, h, http.MethodPost, "/api/invites/42", token)

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200 (body %s)", rec.Code, rec.Body)
	}
	if strings.TrimSpace(rec.Body.String()) != "{}" {
		t.Fatalf("body = %s, want {}", rec.Body)
	}
	if want := (store.CreateInviteParams{SenderID: callerID, RecipientID: 42}); *invites.created != want {
		t.Fatalf("created %+v, want %+v", *invites.created, want)
	}
}

func TestSendInviteToYourselfIsBadRequest(t *testing.T) {
	invites := &fakeInvites{}
	h, token := newInvitesRouter(t, invites, callerID)

	rec := call(t, h, http.MethodPost, "/api/invites/7", token)

	if rec.Code != http.StatusBadRequest {
		t.Fatalf("status = %d, want 400", rec.Code)
	}
	if invites.calls != 0 {
		t.Fatal("the database must not be queried")
	}
}

func TestSendInviteMapsDatabaseRulesToStatuses(t *testing.T) {
	cases := []struct {
		err  error
		want int
	}{
		{pgError("23505", "invites_pair_key"), http.StatusConflict},
		{pgError("23514", "invites_not_friends"), http.StatusConflict},
		{pgError("23514", "invites_not_self"), http.StatusBadRequest},
		{pgError("23503", "invites_recipient_id_fkey"), http.StatusNotFound},
		{pgError("23503", "invites_sender_id_fkey"), http.StatusUnauthorized},
		{errors.New("connection reset by db.internal:5432"), http.StatusInternalServerError},
	}
	for _, c := range cases {
		h, token := newInvitesRouter(t, &fakeInvites{createErr: c.err}, callerID)

		rec := call(t, h, http.MethodPost, "/api/invites/42", token)

		if rec.Code != c.want {
			t.Errorf("%v: status = %d, want %d", c.err, rec.Code, c.want)
		}
		if strings.Contains(rec.Body.String(), "db.internal") {
			t.Errorf("%v: body leaks the cause: %s", c.err, rec.Body)
		}
	}
}

func TestListInvitesOfAnotherUserIsForbidden(t *testing.T) {
	invites := &fakeInvites{}
	h, token := newInvitesRouter(t, invites, callerID)

	rec := call(t, h, http.MethodGet, "/api/invites/42", token)

	if rec.Code != http.StatusForbidden {
		t.Fatalf("status = %d, want 403", rec.Code)
	}
	if invites.calls != 0 {
		t.Fatal("the database must not be queried")
	}
}

func TestListInvitesReturnsIncomingAndOutgoing(t *testing.T) {
	sent := time.Date(2026, 12, 20, 10, 0, 0, 0, time.UTC)
	avatar := "https://example.com/bob.png"
	invites := &fakeInvites{
		incoming: []store.ListIncomingInvitesRow{{ID: 3, CreatedAt: sent, SenderID: 42, SenderName: "Bob", SenderAvatarUrl: &avatar}},
		outgoing: []store.ListOutgoingInvitesRow{{ID: 4, CreatedAt: sent, RecipientID: 43, RecipientName: "Cara"}},
	}
	h, token := newInvitesRouter(t, invites, callerID)

	rec := call(t, h, http.MethodGet, "/api/invites/7", token)

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200 (body %s)", rec.Code, rec.Body)
	}
	got := decodeBody[invitesBody](t, rec)
	if len(got.Incoming) != 1 || len(got.Outgoing) != 1 {
		t.Fatalf("body = %+v, want one invite each way", got)
	}
	in, out := got.Incoming[0], got.Outgoing[0]
	if in.ID != 3 || in.Sender != (summaryBody{ID: 42, Name: "Bob", Avatar: avatar}) || !in.CreatedAt.Equal(sent) {
		t.Errorf("incoming = %+v", in)
	}
	if out.ID != 4 || out.Recipient != (summaryBody{ID: 43, Name: "Cara"}) || !out.CreatedAt.Equal(sent) {
		t.Errorf("outgoing = %+v", out)
	}
	if *invites.listedID != callerID {
		t.Errorf("listed invites of %d, want the caller", *invites.listedID)
	}
	if cc := rec.Header().Get("Cache-Control"); cc != "no-store" {
		t.Errorf("Cache-Control = %q, want no-store", cc)
	}
}

func TestListInvitesWithNoneReturnsEmptyArrays(t *testing.T) {
	h, token := newInvitesRouter(t, &fakeInvites{}, callerID)

	rec := call(t, h, http.MethodGet, "/api/invites/7", token)

	if body := strings.TrimSpace(rec.Body.String()); body != `{"incoming":[],"outgoing":[]}` {
		t.Fatalf("body = %s, want empty arrays, not null", body)
	}
}

func TestListInvitesHidesInternalErrors(t *testing.T) {
	h, token := newInvitesRouter(t, &fakeInvites{listErr: errors.New("db.internal down")}, callerID)

	rec := call(t, h, http.MethodGet, "/api/invites/7", token)

	if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db.internal") {
		t.Fatalf("status %d, body %s; want a generic 500", rec.Code, rec.Body)
	}
}

func TestAcceptAndDeclineActOnTheInviteFromThatUser(t *testing.T) {
	for _, action := range []string{"accept", "decline"} {
		invites := &fakeInvites{rows: 1}
		h, token := newInvitesRouter(t, invites, callerID)

		rec := call(t, h, http.MethodPost, "/api/invites/42/"+action, token)

		if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != "{}" {
			t.Errorf("%s: status %d, body %s; want 200 and {}", action, rec.Code, rec.Body)
		}
		var sender, recipient int64
		if action == "accept" {
			sender, recipient = invites.accepted.SenderID, invites.accepted.RecipientID
		} else {
			sender, recipient = invites.declined.SenderID, invites.declined.RecipientID
		}
		if sender != 42 || recipient != callerID {
			t.Errorf("%s: acted on %d → %d, want 42 → %d", action, sender, recipient, callerID)
		}
	}
}

func TestAcceptAndDeclineWithoutAPendingInviteIsNotFound(t *testing.T) {
	for _, action := range []string{"accept", "decline"} {
		h, token := newInvitesRouter(t, &fakeInvites{rows: 0}, callerID)

		rec := call(t, h, http.MethodPost, "/api/invites/42/"+action, token)

		if rec.Code != http.StatusNotFound {
			t.Errorf("%s: status = %d, want 404", action, rec.Code)
		}
	}
}

func TestAcceptAndDeclineHideInternalErrors(t *testing.T) {
	for _, action := range []string{"accept", "decline"} {
		h, token := newInvitesRouter(t, &fakeInvites{rowsErr: errors.New("db.internal down")}, callerID)

		rec := call(t, h, http.MethodPost, "/api/invites/42/"+action, token)

		if rec.Code != http.StatusInternalServerError || strings.Contains(rec.Body.String(), "db.internal") {
			t.Errorf("%s: status %d, body %s; want a generic 500", action, rec.Code, rec.Body)
		}
	}
}

// The whole lifecycle against the real constraints.
func TestInvitesLifecycleAgainstTheDatabase(t *testing.T) {
	q := newTestQueries(t, "kaquiz_http_invites")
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
	ana, bob, cara := seed("ana"), seed("bob"), seed("cara")
	tokens := newTestTokens(t)
	h := NewRouter(Deps{Tokens: tokens, Invites: q})
	tokenOf := func(u store.User) string {
		t.Helper()
		token, err := tokens.Issue(u.ID)
		if err != nil {
			t.Fatal(err)
		}
		return token
	}
	asAna, asBob, asCara := tokenOf(ana), tokenOf(bob), tokenOf(cara)
	invitesOf := func(u store.User) string { return "/api/invites/" + strconv.FormatInt(u.ID, 10) }

	steps := []struct {
		name         string
		method, path string
		token        string
		want         int
	}{
		{"ana invites bob", http.MethodPost, invitesOf(bob), asAna, http.StatusOK},
		{"ana invites bob again", http.MethodPost, invitesOf(bob), asAna, http.StatusConflict},
		{"bob invites ana back", http.MethodPost, invitesOf(ana), asBob, http.StatusConflict},
		{"ana invites nobody", http.MethodPost, "/api/invites/999999", asAna, http.StatusNotFound},
		{"bob reads ana's invites", http.MethodGet, invitesOf(ana), asBob, http.StatusForbidden},
		{"ana accepts an invite bob never sent", http.MethodPost, invitesOf(bob) + "/accept", asAna, http.StatusNotFound},
		{"bob accepts ana", http.MethodPost, invitesOf(ana) + "/accept", asBob, http.StatusOK},
		{"bob accepts ana twice", http.MethodPost, invitesOf(ana) + "/accept", asBob, http.StatusNotFound},
		{"ana invites her friend bob", http.MethodPost, invitesOf(bob), asAna, http.StatusConflict},
		{"ana invites cara", http.MethodPost, invitesOf(cara), asAna, http.StatusOK},
	}
	for _, s := range steps {
		if rec := call(t, h, s.method, s.path, s.token); rec.Code != s.want {
			t.Fatalf("%s: status = %d, want %d (body %s)", s.name, rec.Code, s.want, rec.Body)
		}
	}

	got := decodeBody[invitesBody](t, call(t, h, http.MethodGet, invitesOf(ana), asAna))
	if len(got.Incoming) != 0 || len(got.Outgoing) != 1 || got.Outgoing[0].Recipient.ID != cara.ID {
		t.Fatalf("ana's invites = %+v, want only the one to cara", got)
	}
	got = decodeBody[invitesBody](t, call(t, h, http.MethodGet, invitesOf(cara), asCara))
	if len(got.Incoming) != 1 || got.Incoming[0].Sender.ID != ana.ID {
		t.Fatalf("cara's invites = %+v, want the one from ana", got)
	}

	if rec := call(t, h, http.MethodPost, invitesOf(ana)+"/decline", asCara); rec.Code != http.StatusOK {
		t.Fatalf("cara declines ana: status = %d, want 200", rec.Code)
	}
	if rec := call(t, h, http.MethodPost, invitesOf(ana)+"/decline", asCara); rec.Code != http.StatusNotFound {
		t.Fatalf("cara declines twice: status = %d, want 404", rec.Code)
	}
	rec := call(t, h, http.MethodGet, invitesOf(cara), asCara)
	if body := strings.TrimSpace(rec.Body.String()); body != `{"incoming":[],"outgoing":[]}` {
		t.Fatalf("cara's invites = %s, want none", body)
	}
}
