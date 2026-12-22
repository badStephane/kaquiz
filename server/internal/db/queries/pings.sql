-- name: AreFriends :one
SELECT EXISTS (
    SELECT 1 FROM friendships
    WHERE user_low  = LEAST(sqlc.arg(user_id)::bigint, sqlc.arg(other_id)::bigint)
      AND user_high = GREATEST(sqlc.arg(user_id)::bigint, sqlc.arg(other_id)::bigint)
)::boolean AS are_friends;

-- name: SendPing :one
-- Records a ping unless the sender pinged this recipient less than a minute
-- ago. No row returned means the limit was hit (429). The upsert on
-- ping_limits locks the pair's row, so two requests at once cannot both pass.
WITH allowed AS (
    INSERT INTO ping_limits (sender_id, recipient_id, last_sent_at)
    VALUES (sqlc.arg(sender_id)::bigint, sqlc.arg(recipient_id)::bigint, now())
    ON CONFLICT (sender_id, recipient_id) DO UPDATE
        SET last_sent_at = excluded.last_sent_at
        WHERE ping_limits.last_sent_at <= excluded.last_sent_at - interval '1 minute'
    RETURNING sender_id, recipient_id
)
INSERT INTO pings (sender_id, recipient_id)
SELECT sender_id, recipient_id FROM allowed
RETURNING id;

-- name: ListPings :many
-- Pings received after since, newest first, from users who are still
-- friends. Capped: the app polls every 5 seconds and shows the latest.
SELECT p.id, p.created_at,
       u.id AS sender_id, u.name AS sender_name, u.avatar_url AS sender_avatar_url
FROM pings p
JOIN users u ON u.id = p.sender_id
JOIN friendships f
  ON f.user_low  = LEAST(p.sender_id, p.recipient_id)
 AND f.user_high = GREATEST(p.sender_id, p.recipient_id)
WHERE p.recipient_id = sqlc.arg(recipient_id)::bigint
  AND p.created_at > sqlc.arg(since)::timestamptz
ORDER BY p.created_at DESC, p.id DESC
LIMIT 50;
