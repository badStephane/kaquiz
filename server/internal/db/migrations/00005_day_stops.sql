-- +goose Up

-- Day history (swagger 1.1): the places each user stayed in over the last
-- 24 hours, for users with share_day on.
--
-- Rather than one row per 5-second point, a row is a stop: UpsertLocation
-- extends the user's latest stop while the new point is close to where it
-- started, and opens a new one otherwise. last_seen_at is the latest point
-- in it. A stop the user only passed through (on the way somewhere) is kept
-- but GET /friends/{id}/history leaves it out.
CREATE TABLE day_stops (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id       bigint           NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    latitude      double precision NOT NULL,
    longitude     double precision NOT NULL,
    arrived_at    timestamptz      NOT NULL DEFAULT now(),
    last_seen_at  timestamptz      NOT NULL DEFAULT now(),
    CONSTRAINT day_stops_latitude_range CHECK (latitude BETWEEN -90 AND 90),
    CONSTRAINT day_stops_longitude_range CHECK (longitude BETWEEN -180 AND 180)
);
CREATE INDEX day_stops_user_arrived_idx ON day_stops (user_id, arrived_at DESC, id DESC);

-- Turning share_day off erases the day already kept, not only what comes next.

-- +goose StatementBegin
CREATE FUNCTION day_stops_forget() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM day_stops WHERE user_id = NEW.id;
    RETURN NULL;
END;
$$;
-- +goose StatementEnd

CREATE TRIGGER day_stops_forget_when_unshared
    AFTER UPDATE OF share_day ON users
    FOR EACH ROW
    WHEN (OLD.share_day AND NOT NEW.share_day)
    EXECUTE FUNCTION day_stops_forget();

-- +goose Down
DROP TRIGGER day_stops_forget_when_unshared ON users;
DROP FUNCTION day_stops_forget();
DROP TABLE day_stops;
