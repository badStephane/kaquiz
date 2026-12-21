package httpapi

import (
	"context"
	"fmt"
	"net/http"
	"strconv"
	"time"

	"github.com/badStephane/kaquiz/server/internal/store"
)

type inviteStore interface {
	CreateInvite(ctx context.Context, arg store.CreateInviteParams) (store.Invite, error)
	ListIncomingInvites(ctx context.Context, userID int64) ([]store.ListIncomingInvitesRow, error)
	ListOutgoingInvites(ctx context.Context, userID int64) ([]store.ListOutgoingInvitesRow, error)
	AcceptInvite(ctx context.Context, arg store.AcceptInviteParams) (int64, error)
	DeclineInvite(ctx context.Context, arg store.DeclineInviteParams) (int64, error)
}

// userSummary is the swagger "UserSummary" definition.
type userSummary struct {
	ID     int64  `json:"id"`
	Name   string `json:"name"`
	Avatar string `json:"avatar"`
}

type incomingInvite struct {
	ID        int64       `json:"id"`
	Sender    userSummary `json:"sender"`
	CreatedAt time.Time   `json:"created_at"`
}

type outgoingInvite struct {
	ID        int64       `json:"id"`
	Recipient userSummary `json:"recipient"`
	CreatedAt time.Time   `json:"created_at"`
}

type invitesResponse struct {
	Incoming []incomingInvite `json:"incoming"`
	Outgoing []outgoingInvite `json:"outgoing"`
}

// emptyObject is the body of a 200 that swagger gives no schema: the app's
// client expects a JSON object on success.
var emptyObject = struct{}{}

// invitesHandler serves /invites/{user_id}. Invites are keyed by the other
// user's id, which is why at most one can be pending per pair.
type invitesHandler struct {
	invites inviteStore
}

// send serves POST /invites/{user_id}. Every rule is a database constraint;
// the self check is repeated here only to skip the round trip.
func (h invitesHandler) send(w http.ResponseWriter, r *http.Request) {
	caller, other, ok := callerAndPathUser(w, r, "user_id")
	if !ok {
		return
	}
	if other == caller {
		writeError(w, http.StatusBadRequest, "you cannot invite yourself")
		return
	}
	_, err := h.invites.CreateInvite(r.Context(), store.CreateInviteParams{SenderID: caller, RecipientID: other})
	switch {
	case err == nil:
		writeJSON(w, http.StatusOK, emptyObject)
	case violates(err, constraintInvitePair):
		writeError(w, http.StatusConflict, "an invite between you and this user is already pending")
	case violates(err, constraintInviteFriends):
		writeError(w, http.StatusConflict, "you are already friends")
	case violates(err, constraintInviteSelf):
		writeError(w, http.StatusBadRequest, "you cannot invite yourself")
	case violates(err, constraintInviteRecipient):
		writeError(w, http.StatusNotFound, "user not found")
	case violates(err, constraintInviteSender):
		// A valid token for a deleted user: the app must sign in again.
		writeError(w, http.StatusUnauthorized, "unauthorized")
	default:
		writeInternalError(w, r, fmt.Errorf("create invite: %w", err))
	}
}

// list serves GET /invites/{user_id}. The user comes from the token; the
// path must name the caller (swagger 1.1), anything else is a 403.
func (h invitesHandler) list(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store") // personal data
	caller, other, ok := callerAndPathUser(w, r, "user_id")
	if !ok {
		return
	}
	if other != caller {
		writeError(w, http.StatusForbidden, "you can only list your own invites")
		return
	}
	incoming, err := h.invites.ListIncomingInvites(r.Context(), caller)
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("list incoming invites: %w", err))
		return
	}
	outgoing, err := h.invites.ListOutgoingInvites(r.Context(), caller)
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("list outgoing invites: %w", err))
		return
	}
	writeJSON(w, http.StatusOK, invitesResponse{
		Incoming: incomingFromRows(incoming),
		Outgoing: outgoingFromRows(outgoing),
	})
}

// accept serves POST /invites/{user_id}/accept: user_id is the sender.
func (h invitesHandler) accept(w http.ResponseWriter, r *http.Request) {
	h.answer(w, r, "accept", func(ctx context.Context, sender, recipient int64) (int64, error) {
		return h.invites.AcceptInvite(ctx, store.AcceptInviteParams{SenderID: sender, RecipientID: recipient})
	})
}

// decline serves POST /invites/{user_id}/decline: user_id is the sender.
func (h invitesHandler) decline(w http.ResponseWriter, r *http.Request) {
	h.answer(w, r, "decline", func(ctx context.Context, sender, recipient int64) (int64, error) {
		return h.invites.DeclineInvite(ctx, store.DeclineInviteParams{SenderID: sender, RecipientID: recipient})
	})
}

// answer runs accept or decline on the invite from user_id to the caller.
// Zero rows affected means there was no such invite.
func (h invitesHandler) answer(w http.ResponseWriter, r *http.Request, action string,
	run func(ctx context.Context, sender, recipient int64) (int64, error)) {
	caller, sender, ok := callerAndPathUser(w, r, "user_id")
	if !ok {
		return
	}
	rows, err := run(r.Context(), sender, caller)
	if err != nil {
		writeInternalError(w, r, fmt.Errorf("%s invite: %w", action, err))
		return
	}
	if rows == 0 {
		writeError(w, http.StatusNotFound, "invitation not found")
		return
	}
	writeJSON(w, http.StatusOK, emptyObject)
}

// callerAndPathUser returns the caller and the user id in the path parameter
// param, writing the error response when either is missing or invalid.
func callerAndPathUser(w http.ResponseWriter, r *http.Request, param string) (caller, other int64, ok bool) {
	other, err := strconv.ParseInt(r.PathValue(param), 10, 64)
	if err != nil || other <= 0 {
		writeError(w, http.StatusBadRequest, param+" must be a positive integer")
		return 0, 0, false
	}
	caller, ok = callerFrom(w, r)
	return caller, other, ok
}

func incomingFromRows(rows []store.ListIncomingInvitesRow) []incomingInvite {
	out := make([]incomingInvite, 0, len(rows))
	for _, row := range rows {
		out = append(out, incomingInvite{
			ID:        row.ID,
			Sender:    userSummary{ID: row.SenderID, Name: row.SenderName, Avatar: valueOrEmpty(row.SenderAvatarUrl)},
			CreatedAt: row.CreatedAt,
		})
	}
	return out
}

func outgoingFromRows(rows []store.ListOutgoingInvitesRow) []outgoingInvite {
	out := make([]outgoingInvite, 0, len(rows))
	for _, row := range rows {
		out = append(out, outgoingInvite{
			ID:        row.ID,
			Recipient: userSummary{ID: row.RecipientID, Name: row.RecipientName, Avatar: valueOrEmpty(row.RecipientAvatarUrl)},
			CreatedAt: row.CreatedAt,
		})
	}
	return out
}
