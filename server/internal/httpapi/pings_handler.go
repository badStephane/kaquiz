package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/badStephane/kaquiz/server/internal/store"
)

// pingWindow is how far back GET /pings looks without a since parameter.
const pingWindow = 10 * time.Minute

// pingInterval is the least time between two pings to the same friend.
const pingInterval = time.Minute

// pingStore is the part of store.Queries the /pings routes use.
type pingStore interface {
	AreFriends(ctx context.Context, arg store.AreFriendsParams) (bool, error)
	SendPing(ctx context.Context, arg store.SendPingParams) (int64, error)
	ListPings(ctx context.Context, arg store.ListPingsParams) ([]store.ListPingsRow, error)
}

// pingResponse is an item of GET /pings.
type pingResponse struct {
	ID        int64       `json:"id"`
	Sender    userSummary `json:"sender"`
	CreatedAt time.Time   `json:"created_at"`
}

type pingsHandler struct {
	pings pingStore
	now   func() time.Time
}

// send serves POST /pings/{friend_id}: the caller waves at a friend, at
// most once a minute per friend. Anyone who is not a friend, the caller
// included, is a 404.
func (h pingsHandler) send(w http.ResponseWriter, r *http.Request) {
	caller, friend, ok := callerAndPathUser(w, r, "friend_id")
	if !ok {
		return
	}
	areFriends, err := h.pings.AreFriends(r.Context(), store.AreFriendsParams{UserID: caller, OtherID: friend})
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("check friendship: %w", err))
		return
	}
	if !areFriends {
		writeError(w, http.StatusNotFound, "friend not found")
		return
	}
	_, err = h.pings.SendPing(r.Context(), store.SendPingParams{SenderID: caller, RecipientID: friend})
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		w.Header().Set("Retry-After", strconv.Itoa(int(pingInterval.Seconds())))
		writeError(w, http.StatusTooManyRequests, "a ping was already sent to this friend less than a minute ago")
	case err != nil:
		writeInternalError(w, r, fmt.Errorf("send ping: %w", err))
	default:
		writeJSON(w, http.StatusOK, emptyObject)
	}
}

// list serves GET /pings: pings received after since (RFC 3339), or in the
// last pingWindow, newest first. The app polls it every 5 seconds.
func (h pingsHandler) list(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store") // personal data
	since := h.now().Add(-pingWindow)
	if raw := r.URL.Query().Get("since"); raw != "" {
		parsed, err := time.Parse(time.RFC3339Nano, raw)
		if err != nil {
			writeError(w, http.StatusBadRequest, "since must be an RFC 3339 date-time")
			return
		}
		since = parsed
	}
	caller, ok := callerFrom(w, r)
	if !ok {
		return
	}
	rows, err := h.pings.ListPings(r.Context(), store.ListPingsParams{RecipientID: caller, Since: since})
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("list pings: %w", err))
		return
	}
	pings := make([]pingResponse, 0, len(rows)) // [] rather than null
	for _, row := range rows {
		pings = append(pings, pingResponse{
			ID:        row.ID,
			Sender:    userSummary{ID: row.SenderID, Name: row.SenderName, Avatar: valueOrEmpty(row.SenderAvatarUrl)},
			CreatedAt: row.CreatedAt.UTC(),
		})
	}
	writeJSON(w, http.StatusOK, pings)
}
