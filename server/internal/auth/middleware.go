package auth

import (
	"context"
	"net/http"
	"strings"
)

const bearerPrefix = "bearer "

type userIDKey struct{}

// WithUserID returns a context carrying the authenticated user's id.
func WithUserID(ctx context.Context, userID int64) context.Context {
	return context.WithValue(ctx, userIDKey{}, userID)
}

// UserID returns the id set by RequireUser.
func UserID(ctx context.Context) (int64, bool) {
	id, ok := ctx.Value(userIDKey{}).(int64)
	return id, ok
}

// accessTokenParser is the part of *TokenIssuer the middleware needs.
type accessTokenParser interface {
	Parse(token string) (int64, error)
}

// RequireUser answers 401 unless the request carries a valid access token in
// its authorization header, then passes the user id on in the context.
//
// swagger.yml does not say whether the header holds "Bearer <token>" or the
// bare token, so both are accepted.
func RequireUser(tokens accessTokenParser) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			userID, err := tokens.Parse(tokenFromHeader(r.Header.Get("Authorization")))
			if err != nil {
				writeUnauthorized(w)
				return
			}
			next.ServeHTTP(w, r.WithContext(WithUserID(r.Context(), userID)))
		})
	}
}

// tokenFromHeader returns "" for any scheme other than Bearer.
func tokenFromHeader(header string) string {
	header = strings.TrimSpace(header)
	if len(header) >= len(bearerPrefix) && strings.EqualFold(header[:len(bearerPrefix)], bearerPrefix) {
		return strings.TrimSpace(header[len(bearerPrefix):])
	}
	if strings.ContainsAny(header, " \t") {
		return "" // another scheme, such as Basic
	}
	return header
}

func writeUnauthorized(w http.ResponseWriter) {
	w.Header().Set("WWW-Authenticate", "Bearer")
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusUnauthorized)
	_, _ = w.Write([]byte(`{"error":"unauthorized"}` + "\n"))
}
