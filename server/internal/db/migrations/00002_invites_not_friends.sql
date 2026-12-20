-- +goose Up

-- Reject an invite between users who are already friends.
--
-- A NOT EXISTS check inside the INSERT is not enough: an invite sent while
-- the pair's pending request is being accepted waits on invites_pair_key,
-- then goes through with a snapshot taken before the friendship existed.
-- This trigger runs after that wait, and its query takes a fresh snapshot
-- under READ COMMITTED, so it sees the committed friendship.
--
-- The error looks like a check violation on "invites_not_friends", the same
-- shape as the table's other rules, so the HTTP layer maps it the same way.

-- +goose StatementBegin
CREATE FUNCTION invites_reject_friends() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM friendships
        WHERE user_low  = LEAST(NEW.sender_id, NEW.recipient_id)
          AND user_high = GREATEST(NEW.sender_id, NEW.recipient_id)
    ) THEN
        RAISE EXCEPTION 'users % and % are already friends', NEW.sender_id, NEW.recipient_id
            USING ERRCODE = 'check_violation',
                  CONSTRAINT = 'invites_not_friends',
                  TABLE = 'invites';
    END IF;
    RETURN NULL;
END;
$$;
-- +goose StatementEnd

CREATE TRIGGER invites_not_friends
    AFTER INSERT ON invites
    FOR EACH ROW EXECUTE FUNCTION invites_reject_friends();

-- +goose Down
DROP TRIGGER invites_not_friends ON invites;
DROP FUNCTION invites_reject_friends();
