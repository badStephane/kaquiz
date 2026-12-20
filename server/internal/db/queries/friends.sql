-- name: ListFriendsWithLocation :many
-- Location columns are NULL for a friend who has never sent a position.
SELECT u.id, u.name, u.avatar_url,
       l.latitude, l.longitude, l.recorded_at
FROM friendships f
JOIN users u
  ON u.id = CASE WHEN f.user_low = sqlc.arg(user_id)::bigint THEN f.user_high ELSE f.user_low END
LEFT JOIN locations l ON l.user_id = u.id
WHERE f.user_low = sqlc.arg(user_id)::bigint OR f.user_high = sqlc.arg(user_id)::bigint
ORDER BY u.name, u.id;

-- name: DeleteFriendship :execrows
-- 0 rows affected means the two users were not friends (404).
DELETE FROM friendships
WHERE user_low  = LEAST(sqlc.arg(user_id)::bigint, sqlc.arg(friend_id)::bigint)
  AND user_high = GREATEST(sqlc.arg(user_id)::bigint, sqlc.arg(friend_id)::bigint);
