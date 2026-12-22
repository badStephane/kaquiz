-- +goose Up

-- "Faire signe" (swagger 1.1): a friend waves at another. The recipient's
-- app polls GET /pings every 5 seconds.
CREATE TABLE pings (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sender_id     bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    recipient_id  bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at    timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pings_not_self CHECK (sender_id <> recipient_id)
);
CREATE INDEX pings_recipient_created_idx ON pings (recipient_id, created_at DESC);

-- When each sender last pinged each recipient: one row per pair, so that
-- "one ping per friend per minute" holds under concurrent requests (the
-- upsert locks the row; a check then an insert on pings would race).
CREATE TABLE ping_limits (
    sender_id     bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    recipient_id  bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    last_sent_at  timestamptz NOT NULL,
    PRIMARY KEY (sender_id, recipient_id)
);

-- +goose Down
DROP TABLE ping_limits;
DROP TABLE pings;
