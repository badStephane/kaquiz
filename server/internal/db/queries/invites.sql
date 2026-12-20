-- name: CreateInvite :one
-- Every rule is a constraint: a pending request in either direction
-- (invites_pair_key), a request to oneself (invites_not_self), users who are
-- already friends (invites_not_friends, a trigger) and an unknown recipient
-- (invites_recipient_id_fkey).
INSERT INTO invites (sender_id, recipient_id)
VALUES (@sender_id, @recipient_id)
RETURNING *;

-- name: ListIncomingInvites :many
SELECT i.id, i.created_at,
       u.id AS sender_id, u.name AS sender_name, u.avatar_url AS sender_avatar_url
FROM invites i
JOIN users u ON u.id = i.sender_id
WHERE i.recipient_id = @user_id
ORDER BY i.created_at DESC, i.id DESC;

-- name: ListOutgoingInvites :many
SELECT i.id, i.created_at,
       u.id AS recipient_id, u.name AS recipient_name, u.avatar_url AS recipient_avatar_url
FROM invites i
JOIN users u ON u.id = i.recipient_id
WHERE i.sender_id = @user_id
ORDER BY i.created_at DESC, i.id DESC;

-- name: DeclineInvite :execrows
-- 0 rows affected means there was no such request (404).
DELETE FROM invites
WHERE sender_id = @sender_id AND recipient_id = @recipient_id;

-- name: AcceptInvite :execrows
-- Deletes the request and creates the friendship in one statement.
-- 0 rows affected means there was no such request (404).
WITH accepted AS (
    DELETE FROM invites
    WHERE sender_id = @sender_id AND recipient_id = @recipient_id
    RETURNING sender_id, recipient_id
)
INSERT INTO friendships (user_low, user_high)
SELECT LEAST(sender_id, recipient_id), GREATEST(sender_id, recipient_id)
FROM accepted;
