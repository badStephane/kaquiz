package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"strings"
	"unicode/utf8"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/store"
)

const (
	// maxNameLength is swagger's maxLength for the name, in characters.
	maxNameLength = 30
	// maxAvatarURLLength bounds what other users' apps will be asked to load.
	maxAvatarURLLength = 2048
	// updateUserMaxBodyBytes fits every field at its longest, with room.
	updateUserMaxBodyBytes = 4 << 10
)

// updateUserRequest is the body of PUT /users. A field left out, or null,
// is not changed.
type updateUserRequest struct {
	Avatar          *string `json:"avatar"`
	Name            *string `json:"name"`
	ProximityAlerts *bool   `json:"proximity_alerts"`
	ShareDay        *bool   `json:"share_day"`
}

// update serves PUT /users: it changes the caller's name, avatar and
// settings, and answers the updated profile.
func (h usersHandler) update(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store") // personal data
	caller, ok := callerFrom(w, r)
	if !ok {
		return
	}
	var req updateUserRequest
	if err := decodeJSON(w, r, &req, updateUserMaxBodyBytes); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	params, err := req.toParams(caller)
	if err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}

	user, err := h.accounts.UpdateUserProfile(r.Context(), params)
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusUnauthorized, "unauthorized")
		return
	}
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("update user profile: %w", err))
		return
	}
	writeJSON(w, http.StatusOK, meFromUser(user))
}

// toParams validates the request. The returned error is safe to send back.
func (req updateUserRequest) toParams(caller int64) (store.UpdateUserProfileParams, error) {
	params := store.UpdateUserProfileParams{
		ID:              caller,
		ProximityAlerts: req.ProximityAlerts,
		ShareDay:        req.ShareDay,
	}
	if req.Name != nil {
		name := strings.TrimSpace(*req.Name)
		if name == "" {
			return params, errors.New("name must not be blank")
		}
		if utf8.RuneCountInString(name) > maxNameLength {
			return params, fmt.Errorf("name must be at most %d characters", maxNameLength)
		}
		params.Name = &name
	}
	if req.Avatar != nil {
		if !isHTTPSURL(*req.Avatar) {
			return params, errors.New("avatar must be an https URL")
		}
		params.AvatarUrl = req.Avatar
	}
	return params, nil
}

func isHTTPSURL(raw string) bool {
	if len(raw) > maxAvatarURLLength {
		return false
	}
	u, err := url.Parse(raw)
	return err == nil && u.Scheme == "https" && u.Host != "" && u.User == nil
}
