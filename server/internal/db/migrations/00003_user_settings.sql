-- +goose Up

-- Privacy settings from swagger 1.1 (Me, PUT /users). Both start on.
-- proximity_alerts: the app alerts when a friend is less than 500 m away.
-- share_day: friends can see the places visited in the last 24 h.
ALTER TABLE users
    ADD COLUMN proximity_alerts boolean NOT NULL DEFAULT true,
    ADD COLUMN share_day        boolean NOT NULL DEFAULT true;

-- +goose Down
ALTER TABLE users
    DROP COLUMN proximity_alerts,
    DROP COLUMN share_day;
