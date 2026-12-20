-- name: UpsertLocation :exec
INSERT INTO locations (user_id, latitude, longitude, recorded_at)
VALUES (@user_id, @latitude, @longitude, now())
ON CONFLICT (user_id) DO UPDATE
    SET latitude    = EXCLUDED.latitude,
        longitude   = EXCLUDED.longitude,
        recorded_at = EXCLUDED.recorded_at;
