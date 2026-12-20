package httpapi

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/auth"
	"github.com/badStephane/kaquiz/server/internal/store"
)

const (
	// A Google ID token is about 1 KB; nothing else is sent to /auth.
	authMaxBodyBytes = 16 << 10
	// googleVerifyTimeout bounds the fetch of Google's signing keys.
	googleVerifyTimeout = 5 * time.Second
	// retryAfterSeconds is suggested to clients when Google is unreachable.
	retryAfterSeconds = "5"
)

// errEmailTaken: a new Google account's email belongs to another user.
var errEmailTaken = errors.New("email already used by another account")

type googleVerifier interface {
	Verify(ctx context.Context, idToken string) (auth.GoogleIdentity, error)
}

type userStore interface {
	UpsertUserFromGoogle(ctx context.Context, arg store.UpsertUserFromGoogleParams) (store.User, error)
	GetUserByGoogleSub(ctx context.Context, googleSub string) (store.User, error)
}

type accessTokenIssuer interface {
	Issue(userID int64) (string, error)
}

type authRequest struct {
	IDToken string `json:"id_token"`
}

type authResponse struct {
	AccessToken string `json:"access_token"`
}

// authHandler serves POST /auth: it exchanges a Google ID token for the
// server's access token, creating the user on first sign-in.
type authHandler struct {
	google googleVerifier
	users  userStore
	tokens accessTokenIssuer
}

func (h authHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store") // the body is a credential
	var req authRequest
	if err := decodeJSON(w, r, &req, authMaxBodyBytes); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	if req.IDToken == "" {
		writeError(w, http.StatusBadRequest, "id_token is required")
		return
	}

	identity, ok := h.verify(w, r, req.IDToken)
	if !ok {
		return
	}
	user, err := h.signIn(r.Context(), identity)
	if errors.Is(err, errEmailTaken) {
		writeError(w, http.StatusConflict, "this email is already used by another account")
		return
	}
	if err != nil {
		writeInternalError(w, r, err)
		return
	}

	token, err := h.tokens.Issue(user.ID)
	if err != nil {
		writeInternalError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, authResponse{AccessToken: token})
}

// verify checks the Google token, writing the error response when it fails.
func (h authHandler) verify(w http.ResponseWriter, r *http.Request, idToken string) (auth.GoogleIdentity, bool) {
	ctx, cancel := context.WithTimeout(r.Context(), googleVerifyTimeout)
	defer cancel()

	identity, err := h.google.Verify(ctx, idToken)
	switch {
	case err == nil:
		return identity, true
	case errors.Is(err, auth.ErrInvalidGoogleToken):
		// The reason never contains the token itself.
		slog.Info("sign-in rejected", "reason", err)
		writeError(w, http.StatusBadRequest, "invalid ID token")
	case errors.Is(err, auth.ErrGoogleUnavailable):
		slog.Warn("sign-in unavailable", "error", err)
		w.Header().Set("Retry-After", retryAfterSeconds)
		writeError(w, http.StatusServiceUnavailable, "sign-in is temporarily unavailable, please retry")
	default:
		writeInternalError(w, r, fmt.Errorf("verify Google token: %w", err))
	}
	return auth.GoogleIdentity{}, false
}

// signIn creates or refreshes the user for a verified Google identity.
//
// If the account's Google email changed to an address another user still
// holds (a recycled address, say), the user is keyed on the Google sub, so
// they sign in with their stored email instead of being locked out. Only a
// brand-new account with a taken email is refused, with errEmailTaken.
func (h authHandler) signIn(ctx context.Context, id auth.GoogleIdentity) (store.User, error) {
	user, err := h.users.UpsertUserFromGoogle(ctx, upsertParams(id))
	if !violates(err, constraintUserEmail) {
		if err != nil {
			return store.User{}, fmt.Errorf("save user: %w", err)
		}
		return user, nil
	}

	existing, err := h.users.GetUserByGoogleSub(ctx, id.Subject)
	if errors.Is(err, pgx.ErrNoRows) {
		return store.User{}, errEmailTaken
	}
	if err != nil {
		return store.User{}, fmt.Errorf("load user after email conflict: %w", err)
	}
	slog.Warn("kept stored email: the Google email belongs to another user", "user_id", existing.ID)
	return existing, nil
}

func upsertParams(id auth.GoogleIdentity) store.UpsertUserFromGoogleParams {
	params := store.UpsertUserFromGoogleParams{GoogleSub: id.Subject, Email: id.Email, Name: id.Name}
	if id.Picture != "" {
		params.AvatarUrl = &id.Picture
	}
	return params
}
