# Decisions

Choices made where the exercise or the original contract left room, and the
reasons for them.

## Signing in with Google

The exercise asks for "authentication via email". The app signs in with a
Google account and identifies the user by its email:

- no password to store, reset or protect;
- the email is verified by Google (`email_verified` is checked), so it can be
  trusted for friend search;
- users are keyed on Google's stable `sub`, so a user who changes their Gmail
  address keeps their account and friends.

The server then issues its own JWT, so only `POST /auth` depends on Google.

## The contract: swagger 1.1.0

`swagger.yml` was extended from the original 1.0.0 to 1.1.0. Every 1.0.0
route, parameter and field is kept; 1.1.0 only adds. It settles the open
points of 1.0.0 as follows.

1. **Authorization header.** Its format was not specified. The server accepts
   `Bearer <token>` or the bare token; the app sends `Bearer`.
2. **Finding a user by email.** `GET /users?email=` matches exactly, ignoring
   case. It answers 400 for a malformed email or the caller's own, 404 for an
   unknown one, and returns `relation` (`none`, `friend`, `invite_sent`,
   `invite_received`), so the app shows the one action that fits before the
   user taps anything.
3. **The current user.** `GET /users/me` returns the caller. `PUT /users`
   takes the name (1 to 30 characters), an `https` avatar, and the two
   settings.
4. **`GET /invites/{user_id}`.** The path parameter is kept for compatibility,
   but the user comes from the token: another user's id is a 403.
5. **Accept and decline** take the sender's id. That works because there is at
   most one pending request per pair, in either direction.
6. **Invite errors:** 400 for inviting oneself, 409 for a pending request in
   either direction or for existing friends, 404 for an unknown user. These
   come from database constraints, so they also hold under concurrent
   requests.
7. **Coordinates.** `POST /locations` takes numbers, required and
   range-checked. `GET /friends` still returns them as strings, as 1.0.0
   did, and `location` is `null` for a friend who never sent one.
8. **`host: example.com`** is a placeholder; the app's base URL is set at
   build time.

Additions in 1.1.0: the two settings, proximity alerts (computed by the app,
no route), pings (`POST /pings/{friend_id}`, `GET /pings`) and the day history
(`GET /friends/{id}/history`).

One behaviour goes beyond the contract: `GET /pings` answers 400 when `since`
is not an RFC 3339 date-time.

## Location

- **Foreground only.** The exercise asks for updates "when the app is open".
  Background tracking would need the "always" permission, which users are
  right to refuse and which app stores scrutinise. The heartbeat stops when
  the app hides and resumes when it returns.
- **Accuracy varies.** The app sends what the device gives, with no minimum
  accuracy. It sends nothing, and does not crash, when permission is refused,
  the location service is off or no fix comes, and it backs off when the
  server is unreachable. Proximity alerts, where a coarse position would be
  misleading, ignore positions less accurate than 500 m.
- **Only the last position is kept**, overwritten every 5 seconds. History
  exists only as stops, only for users who share their day, and only for 24
  hours.

## "Online" and stale positions

There is no presence service: a friend is "en ligne" when their last position
is less than a minute old. Every position shows its age ("Awa · 5 s",
"il y a 2 h"), and stale pins are grey, so an old position is never mistaken
for a current one.

## Design adjusted to the contract

The mockups were adapted to what the API provides, rather than the API
growing to fit them:

- the friend sheet shows no email, since `GET /friends` returns none;
- there is no photo upload: the avatar is the Google picture, or initials;
- the text for pings and alerts is gender-neutral ("À 850 m") instead of the
  mockup's "Elle est à".

## Day history

- **Stops, not points.** One row per place, extended while the user stays
  within 150 m, keeps the table small and makes the history readable. A place
  counts as a stop after 5 minutes; shorter ones were on the way.
- **Turning sharing off erases the day**, not only what comes next.
- **Place names come from the phone.** The swagger allows an empty `place`.
  Naming places on the server would send every user's stops to a geocoding
  service and add a dependency; the phone's own geocoder (Apple's or
  Google's) needs no key.

## Pings

At most one ping per friend per minute (429 with `Retry-After`), so pings
cannot be used to spam a friend. They are delivered only while the app is
open, through the same 5-second polling as the friend list; there are no
push notifications.

## Not done

- Push notifications, for pings and alerts while the app is closed.
- Account deletion and "Sign in with Apple", which the App Store would
  require before publication.
- Refresh tokens: after 7 days the user signs in again.
