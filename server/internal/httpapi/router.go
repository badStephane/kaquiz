package httpapi

import (
	"net/http"

	"github.com/badStephane/kaquiz/server/internal/auth"
)

// basePath matches swagger.yml.
const basePath = "/api"

// Deps are the services the handlers use.
type Deps struct {
	Google    googleVerifier
	Users     userStore
	Accounts  accountStore
	Invites   inviteStore
	Locations locationStore
	Friends   friendStore
	Tokens    *auth.TokenIssuer
}

// NewRouter returns the API's handler. Every route other than POST /auth
// sits behind auth.RequireUser(d.Tokens).
func NewRouter(d Deps) http.Handler {
	mux := http.NewServeMux()
	signedIn := auth.RequireUser(d.Tokens)

	mux.Handle("POST "+basePath+"/auth", authHandler{google: d.Google, users: d.Users, tokens: d.Tokens})

	users := usersHandler{accounts: d.Accounts}
	mux.Handle("GET "+basePath+"/users", signedIn(http.HandlerFunc(users.search)))
	mux.Handle("GET "+basePath+"/users/me", signedIn(http.HandlerFunc(users.me)))
	mux.Handle("PUT "+basePath+"/users", signedIn(http.HandlerFunc(users.update)))

	invites := invitesHandler{invites: d.Invites}
	mux.Handle("POST "+basePath+"/invites/{user_id}", signedIn(http.HandlerFunc(invites.send)))
	mux.Handle("GET "+basePath+"/invites/{user_id}", signedIn(http.HandlerFunc(invites.list)))
	mux.Handle("POST "+basePath+"/invites/{user_id}/accept", signedIn(http.HandlerFunc(invites.accept)))
	mux.Handle("POST "+basePath+"/invites/{user_id}/decline", signedIn(http.HandlerFunc(invites.decline)))

	locations := locationsHandler{locations: d.Locations}
	mux.Handle("POST "+basePath+"/locations", signedIn(http.HandlerFunc(locations.submit)))

	friends := friendsHandler{friends: d.Friends}
	mux.Handle("GET "+basePath+"/friends", signedIn(http.HandlerFunc(friends.list)))
	mux.Handle("DELETE "+basePath+"/friends/{id}", signedIn(http.HandlerFunc(friends.remove)))
	return mux
}
