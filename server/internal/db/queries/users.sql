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
SET name       = COALESCE(sqlc.narg(name), name),
    avatar_url = COALESCE(sqlc.narg(avatar_url), avatar_url),
    updated_at = now()
WHERE id = @id
RETURNING *;
