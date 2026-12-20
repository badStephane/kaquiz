package httpapi

import (
	"net/http"

	"github.com/badStephane/kaquiz/server/internal/auth"
)

// basePath matches swagger.yml.
const basePath = "/api"

// Deps are the services the handlers use.
type Deps struct {
	Google     googleVerifier
	Users      userStore
	UserSearch userFinder
	Tokens     *auth.TokenIssuer
}

// NewRouter returns the API's handler. Every route other than POST /auth
// sits behind auth.RequireUser(d.Tokens).
func NewRouter(d Deps) http.Handler {
	mux := http.NewServeMux()
	signedIn := auth.RequireUser(d.Tokens)

	mux.Handle("POST "+basePath+"/auth", authHandler{google: d.Google, users: d.Users, tokens: d.Tokens})

	users := usersHandler{finder: d.UserSearch}
	mux.Handle("GET "+basePath+"/users", signedIn(http.HandlerFunc(users.search)))
	return mux
}
