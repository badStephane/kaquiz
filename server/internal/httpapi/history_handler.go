package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/store"
)

// dayWindow is how far back the day history goes.
const dayWindow = 24 * time.Hour

// minStay is how long the user must stay in a place for it to be a stop.
// Shorter stops were on the way somewhere and are left out, except the
// latest one.
const minStay = 5 * time.Minute

// currentWindow is how recent the latest stop's last point must be for
// that stop to be where the friend is now: its left_at is then empty. The
// app sends a point every 5 seconds, backing off to 60 when the network
// fails.
const currentWindow = 2 * time.Minute

// historyStore is the part of store.Queries GET /friends/{id}/history uses.
type historyStore interface {
	FriendSharesDay(ctx context.Context, arg store.FriendSharesDayParams) (bool, error)
	ListDayStops(ctx context.Context, arg store.ListDayStopsParams) ([]store.ListDayStopsRow, error)
}

// dayResponse is the body of GET /friends/{id}/history.
type dayResponse struct {
	Shared bool      `json:"shared"`
	Stops  []dayStop `json:"stops"`
}

// dayStop is one place of the day. Place is empty: the server does no
// reverse geocoding (swagger allows it), the app names the place.
type dayStop struct {
	Latitude  float64   `json:"latitude"`
	Longitude float64   `json:"longitude"`
	Place     string    `json:"place"`
	ArrivedAt time.Time `json:"arrived_at"`
	LeftAt    string    `json:"left_at"`
}

type historyHandler struct {
	history historyStore
	now     func() time.Time
}

// day serves GET /friends/{id}/history: the places the friend stayed in
// over the last 24 hours, newest first. A friend who does not share their
// day gets shared: false and no stops; anyone who is not a friend is a 404.
func (h historyHandler) day(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store") // personal data
	caller, friend, ok := callerAndPathUser(w, r, "id")
	if !ok {
		return
	}
	shared, err := h.history.FriendSharesDay(r.Context(), store.FriendSharesDayParams{UserID: caller, FriendID: friend})
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		writeError(w, http.StatusNotFound, "friend not found")
		return
	case err != nil:
		writeInternalError(w, r, fmt.Errorf("check day sharing: %w", err))
		return
	case !shared:
		writeJSON(w, http.StatusOK, dayResponse{Shared: false, Stops: []dayStop{}})
		return
	}

	now := h.now()
	rows, err := h.history.ListDayStops(r.Context(), store.ListDayStopsParams{
		UserID:         friend,
		Since:          now.Add(-dayWindow),
		MinStaySeconds: minStay.Seconds(),
	})
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("list day stops: %w", err))
		return
	}
	writeJSON(w, http.StatusOK, dayResponse{Shared: true, Stops: toDayStops(rows, now)})
}

// toDayStops turns the rows, newest first, into the response.
func toDayStops(rows []store.ListDayStopsRow, now time.Time) []dayStop {
	stops := make([]dayStop, 0, len(rows))
	for i, row := range rows {
		leftAt := row.LastSeenAt.UTC().Format(time.RFC3339Nano)
		if i == 0 && now.Sub(row.LastSeenAt) <= currentWindow {
			leftAt = ""
		}
		stops = append(stops, dayStop{
			Latitude:  row.Latitude,
			Longitude: row.Longitude,
			ArrivedAt: row.ArrivedAt.UTC(),
			LeftAt:    leftAt,
		})
	}
	return stops
}
