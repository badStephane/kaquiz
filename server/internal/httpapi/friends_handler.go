package httpapi

import (
	"context"
	"fmt"
	"net/http"
	"strconv"
	"time"

	"github.com/badStephane/kaquiz/server/internal/store"
)

// friendStore is the part of store.Queries the /friends routes use.
type friendStore interface {
	ListFriendsWithLocation(ctx context.Context, userID int64) ([]store.ListFriendsWithLocationRow, error)
	DeleteFriendship(ctx context.Context, arg store.DeleteFriendshipParams) (int64, error)
}

// friendResponse is an item of GET /friends.
type friendResponse struct {
	ID       int64           `json:"id"`
	Name     string          `json:"name"`
	Avatar   string          `json:"avatar"`
	Location *friendLocation `json:"location"` // null: never sent one
}

// friendLocation keeps the coordinates as strings, as swagger 1.0.0 did.
type friendLocation struct {
	Latitude  string `json:"latitude"`
	Longitude string `json:"longitude"`
	Timestamp string `json:"timestamp"`
}

type friendsHandler struct {
	friends friendStore
}

// list serves GET /friends: every friend with their last known position.
// The app polls it every 5 seconds.
func (h friendsHandler) list(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store") // personal data
	caller, ok := callerFrom(w, r)
	if !ok {
		return
	}
	rows, err := h.friends.ListFriendsWithLocation(r.Context(), caller)
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("list friends: %w", err))
		return
	}
	friends := make([]friendResponse, 0, len(rows)) // [] rather than null
	for _, row := range rows {
		friends = append(friends, friendResponse{
			ID:       row.ID,
			Name:     row.Name,
			Avatar:   valueOrEmpty(row.AvatarUrl),
			Location: locationOf(row),
		})
	}
	writeJSON(w, http.StatusOK, friends)
}

// remove serves DELETE /friends/{id}. The friendship is stored once per
// pair, so it ends for both users. Zero rows means they were not friends.
func (h friendsHandler) remove(w http.ResponseWriter, r *http.Request) {
	caller, friend, ok := callerAndPathUser(w, r, "id")
	if !ok {
		return
	}
	rows, err := h.friends.DeleteFriendship(r.Context(), store.DeleteFriendshipParams{UserID: caller, FriendID: friend})
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("delete friendship: %w", err))
		return
	}
	if rows == 0 {
		writeError(w, http.StatusNotFound, "friend not found")
		return
	}
	writeJSON(w, http.StatusOK, emptyObject)
}

func locationOf(row store.ListFriendsWithLocationRow) *friendLocation {
	if row.Latitude == nil || row.Longitude == nil || row.RecordedAt == nil {
		return nil
	}
	return &friendLocation{
		Latitude:  formatCoordinate(*row.Latitude),
		Longitude: formatCoordinate(*row.Longitude),
		Timestamp: row.RecordedAt.UTC().Format(time.RFC3339Nano),
	}
}

// formatCoordinate writes the shortest exact decimal, never an exponent
// ("0.000001", not "1e-06"), so any client can parse it.
func formatCoordinate(v float64) string {
	return strconv.FormatFloat(v, 'f', -1, 64)
}
