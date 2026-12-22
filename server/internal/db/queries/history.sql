-- name: FriendSharesDay :one
-- The friend's share_day setting. No row means the two users are not
-- friends (404).
SELECT u.share_day
FROM users u
JOIN friendships f
  ON f.user_low  = LEAST(sqlc.arg(user_id)::bigint, u.id)
 AND f.user_high = GREATEST(sqlc.arg(user_id)::bigint, u.id)
WHERE u.id = sqlc.arg(friend_id)::bigint;

-- name: ListDayStops :many
-- The user's stops last seen after since, newest first: the latest one,
-- wherever it is, and the earlier ones where they stayed at least
-- min_stay_seconds (the others were on the way).
WITH recent AS (
    SELECT id, latitude, longitude, arrived_at, last_seen_at,
           row_number() OVER (ORDER BY arrived_at DESC, id DESC) AS rank
    FROM day_stops
    WHERE user_id = sqlc.arg(user_id)::bigint
      AND last_seen_at > sqlc.arg(since)::timestamptz
)
SELECT id, latitude, longitude, arrived_at, last_seen_at
FROM recent
WHERE rank = 1
   OR extract(epoch FROM last_seen_at - arrived_at) >= sqlc.arg(min_stay_seconds)::float8
ORDER BY arrived_at DESC, id DESC
LIMIT 100;
