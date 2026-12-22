package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"

	"github.com/badStephane/kaquiz/server/internal/store"
)

// locationMaxBodyBytes fits {"latitude":…,"longitude":…} with room to spare.
const locationMaxBodyBytes = 1 << 10

// locationStore is the part of store.Queries POST /locations uses.
type locationStore interface {
	UpsertLocation(ctx context.Context, arg store.UpsertLocationParams) error
}

// locationRequest is the body of POST /locations. Pointers tell a missing
// coordinate from 0, which is a valid one.
type locationRequest struct {
	Latitude  *float64 `json:"latitude"`
	Longitude *float64 `json:"longitude"`
}

type locationsHandler struct {
	locations locationStore
}

// submit serves POST /locations: it replaces the caller's last known
// position and, if they share their day, adds it to their day history. The
// app sends one every 5 seconds while it is open.
func (h locationsHandler) submit(w http.ResponseWriter, r *http.Request) {
	caller, ok := callerFrom(w, r)
	if !ok {
		return
	}
	var req locationRequest
	if err := decodeJSON(w, r, &req, locationMaxBodyBytes); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	params, err := req.toParams(caller)
	if err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}

	err = h.locations.UpsertLocation(r.Context(), params)
	switch {
	case err == nil:
		writeJSON(w, http.StatusOK, emptyObject)
	case violates(err, constraintLocationUser):
		// A valid token for a user that no longer exists.
		writeError(w, http.StatusUnauthorized, "unauthorized")
	case violates(err, constraintLatitudeRange), violates(err, constraintLongitudeRange):
		// toParams checks the same ranges; this is the database's backstop.
		writeError(w, http.StatusBadRequest, "coordinates out of range")
	default:
		writeInternalError(w, r, fmt.Errorf("upsert location: %w", err))
	}
}

// toParams validates the request. The returned error is safe to send back.
func (req locationRequest) toParams(caller int64) (store.UpsertLocationParams, error) {
	if req.Latitude == nil || req.Longitude == nil {
		return store.UpsertLocationParams{}, errors.New("latitude and longitude are required")
	}
	lat, lng := *req.Latitude, *req.Longitude
	if lat < -90 || lat > 90 {
		return store.UpsertLocationParams{}, errors.New("latitude must be between -90 and 90")
	}
	if lng < -180 || lng > 180 {
		return store.UpsertLocationParams{}, errors.New("longitude must be between -180 and 180")
	}
	return store.UpsertLocationParams{UserID: caller, Latitude: lat, Longitude: lng}, nil
}
