package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/mail"
	"strings"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/auth"
	"github.com/badStephane/kaquiz/server/internal/store"
)

// maxEmailLength is the longest address SMTP allows (RFC 5321).
const maxEmailLength = 254

type userFinder interface {
	FindUserByEmail(ctx context.Context, arg store.FindUserByEmailParams) (store.FindUserByEmailRow, error)
}

// userSearchResponse is the body of GET /users?email=. Relation is one of
// none, friend, invite_sent or invite_received.
type userSearchResponse struct {
	ID       int64  `json:"id"`
	Name     string `json:"name"`
	Avatar   string `json:"avatar"`
	Email    string `json:"email"`
	Relation string `json:"relation"`
}

type usersHandler struct {
	finder userFinder
}

// search serves GET /users?email=: an exact, case-insensitive match, with
// the found user's relation to the caller.
func (h usersHandler) search(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store") // personal data
	caller, ok := auth.UserID(r.Context())
	if !ok {
		writeInternalError(w, r, errors.New("user search reached without RequireUser"))
		return
	}
	email, ok := parseSearchEmail(r.URL.Query().Get("email"))
	if !ok {
		writeError(w, http.StatusBadRequest, "email must be a valid email address")
		return
	}

	row, err := h.finder.FindUserByEmail(r.Context(), store.FindUserByEmailParams{CallerID: caller, Email: email})
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "no user with this email")
		return
	}
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("find user by email: %w", err))
		return
	}
	if row.ID == caller {
		writeError(w, http.StatusBadRequest, "this is your own email")
		return
	}
	writeJSON(w, http.StatusOK, userSearchResponse{
		ID:       row.ID,
		Name:     row.Name,
		Avatar:   valueOrEmpty(row.AvatarUrl),
		Email:    row.Email,
		Relation: row.Relation,
	})
}

// parseSearchEmail accepts a single bare address ("bob@example.com"), not a
// display name or a list.
func parseSearchEmail(raw string) (string, bool) {
	email := strings.TrimSpace(raw)
	if email == "" || len(email) > maxEmailLength {
		return "", false
	}
	addr, err := mail.ParseAddress(email)
	if err != nil || addr.Name != "" || addr.Address != email {
		return "", false
	}
	return email, true
}

func valueOrEmpty(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}
