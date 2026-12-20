-- name: UpsertUserFromGoogle :one
-- First sign-in creates the user with Google's name and picture. Later
-- sign-ins only refresh the email, so profile edits are kept.
INSERT INTO users (google_sub, email, name, avatar_url)
VALUES (@google_sub, @email, @name, sqlc.narg(avatar_url))
ON CONFLICT (google_sub) DO UPDATE
    SET email = EXCLUDED.email,
        updated_at = now()
RETURNING *;

-- name: GetUserByGoogleSub :one
SELECT * FROM users WHERE google_sub = $1;

-- name: GetUserByID :one
SELECT * FROM users WHERE id = $1;

-- name: GetUserByEmail :one
SELECT * FROM users WHERE lower(email) = lower(@email);

-- name: UpdateUserProfile :one
-- A NULL argument leaves that field unchanged.
UPDATE users
SET name             = COALESCE(sqlc.narg(name), name),
    avatar_url       = COALESCE(sqlc.narg(avatar_url), avatar_url),
    proximity_alerts = COALESCE(sqlc.narg(proximity_alerts), proximity_alerts),
    share_day        = COALESCE(sqlc.narg(share_day), share_day),
    updated_at       = now()
WHERE id = @id
RETURNING *;

-- name: FindUserByEmail :one
-- Friend search (GET /users?email=): exact match ignoring case, with the
-- found user's relation to the caller. invites_pair_key and the friendship
-- trigger keep the three cases exclusive; friend is checked first anyway.
SELECT u.id, u.email, u.name, u.avatar_url,
       (CASE
            WHEN EXISTS (SELECT 1 FROM friendships f
                         WHERE f.user_low  = LEAST(u.id, sqlc.arg(caller_id)::bigint)
                           AND f.user_high = GREATEST(u.id, sqlc.arg(caller_id)::bigint))
                THEN 'friend'
            WHEN EXISTS (SELECT 1 FROM invites i
                         WHERE i.sender_id = sqlc.arg(caller_id)::bigint AND i.recipient_id = u.id)
                THEN 'invite_sent'
            WHEN EXISTS (SELECT 1 FROM invites i
                         WHERE i.sender_id = u.id AND i.recipient_id = sqlc.arg(caller_id)::bigint)
                THEN 'invite_received'
            ELSE 'none'
        END)::text AS relation
FROM users u
WHERE lower(u.email) = lower(sqlc.arg(email));
