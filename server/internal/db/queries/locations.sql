-- name: UpsertLocation :exec
-- Replaces the user's last known position and, when they share their day,
-- records the point in day_stops, in one statement:
--   - the latest stop is extended while the point is within 150 m of where
--     that stop started (great-circle distance, Earth radius 6 371 km);
--   - otherwise a new stop starts here;
--   - stops last seen more than 24 hours ago are dropped. The latest one is
--     kept: it is still where the user is, and it may be the one extended.
WITH saved AS (
    INSERT INTO locations (user_id, latitude, longitude, recorded_at)
    VALUES (sqlc.arg(user_id)::bigint, sqlc.arg(latitude)::float8, sqlc.arg(longitude)::float8, now())
    ON CONFLICT (user_id) DO UPDATE
        SET latitude    = EXCLUDED.latitude,
            longitude   = EXCLUDED.longitude,
            recorded_at = EXCLUDED.recorded_at
    RETURNING user_id
),
-- Reading saved makes the locations write run first, so an out-of-range
-- point fails on locations_*_range, the constraints the handler maps.
sharing AS (
    SELECT u.id FROM users u JOIN saved ON saved.user_id = u.id WHERE u.share_day
),
latest AS (
    SELECT s.id, s.latitude, s.longitude
    FROM day_stops s
    WHERE s.user_id = sqlc.arg(user_id)::bigint
    ORDER BY s.arrived_at DESC, s.id DESC
    LIMIT 1
),
extended AS (
    UPDATE day_stops s
    SET last_seen_at = now()
    FROM latest, sharing
    WHERE s.id = latest.id
      AND 2 * 6371000 * asin(least(1, sqrt(
            power(sin(radians(sqlc.arg(latitude)::float8 - latest.latitude) / 2), 2)
            + cos(radians(latest.latitude)) * cos(radians(sqlc.arg(latitude)::float8))
              * power(sin(radians(sqlc.arg(longitude)::float8 - latest.longitude) / 2), 2)
          ))) <= 150
    RETURNING s.id
),
pruned AS (
    DELETE FROM day_stops
    WHERE user_id = sqlc.arg(user_id)::bigint
      AND last_seen_at < now() - interval '24 hours'
      AND id NOT IN (SELECT id FROM latest)
)
INSERT INTO day_stops (user_id, latitude, longitude)
SELECT sharing.id, sqlc.arg(latitude)::float8, sqlc.arg(longitude)::float8
FROM sharing
WHERE NOT EXISTS (SELECT 1 FROM extended);
