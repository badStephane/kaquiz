-- +goose Up

-- A user is created on first Google sign-in. google_sub (the token's "sub"
-- claim) is the stable identity; the email can change on Google's side.
CREATE TABLE users (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    google_sub  text        NOT NULL UNIQUE,
    email       text        NOT NULL,
    name        text        NOT NULL DEFAULT '',
    avatar_url  text,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT users_email_not_blank CHECK (email <> '')
);

-- Friend search is by email and must ignore case.
CREATE UNIQUE INDEX users_email_lower_key ON users (lower(email));

-- Pending friend requests only: accepting or declining deletes the row.
CREATE TABLE invites (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sender_id     bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    recipient_id  bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at    timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT invites_not_self CHECK (sender_id <> recipient_id)
);

-- At most one pending request per pair, whichever way it was sent. The API
-- accepts and declines by the other user's id, so this must stay unique.
CREATE UNIQUE INDEX invites_pair_key
    ON invites (LEAST(sender_id, recipient_id), GREATEST(sender_id, recipient_id));
CREATE INDEX invites_sender_idx ON invites (sender_id);
CREATE INDEX invites_recipient_idx ON invites (recipient_id);

-- One row per friendship, stored with the smaller id first.
CREATE TABLE friendships (
    user_low    bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    user_high   bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_low, user_high),
    CONSTRAINT friendships_ordered CHECK (user_low < user_high)
);
CREATE INDEX friendships_user_high_idx ON friendships (user_high);

-- Last known location only: each update overwrites the previous one.
CREATE TABLE locations (
    user_id      bigint           PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    latitude     double precision NOT NULL,
    longitude    double precision NOT NULL,
    recorded_at  timestamptz      NOT NULL DEFAULT now(),
    CONSTRAINT locations_latitude_range CHECK (latitude BETWEEN -90 AND 90),
    CONSTRAINT locations_longitude_range CHECK (longitude BETWEEN -180 AND 180)
);

-- +goose Down
DROP TABLE locations;
DROP TABLE friendships;
DROP TABLE invites;
DROP TABLE users;
