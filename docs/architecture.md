# Architecture

## Overview

```
 Flutter app ──HTTPS/JSON──▶ Go API (net/http) ──pgx──▶ PostgreSQL 16
      │                          │
      └── Google Sign-In ──▶ Google ID token ──▶ checked by the API
```

The app signs in with Google, then exchanges Google's ID token for the
server's own access token. Every other call carries that token. While the app
is in the foreground it sends its position every 5 seconds and polls the
friend list and the pings at the same pace. Nothing runs in the background.

## Server (`server/`)

### Request flow

`cmd/api/main.go` reads the configuration (`internal/config`), connects to
PostgreSQL, applies the migrations embedded in the binary, then serves the
router from `internal/httpapi`.

- **Routing** uses the standard library's path patterns (Go 1.22+), one
  handler file per swagger resource: `auth`, `users`, `invites`, `locations`,
  `friends`, `history`, `pings`.
- **Authentication:** `POST /api/auth` is the only open route. Every other
  route is wrapped in `auth.RequireUser`, which checks the access token and
  puts the caller's id in the request context.
- **Handlers depend on small interfaces** (`userStore`, `pingStore`...)
  rather than on the database, so most handler tests use fakes. Tests that
  check a database rule run against a real PostgreSQL.
- **Errors** are JSON `{"error": "..."}`. Database errors are logged and
  answered with a generic 500. A 200 that the swagger gives no body returns
  `{}`.

### Authentication

1. The app gets a Google ID token whose audience is the project's web
   client.
2. `POST /api/auth` checks it with `google.golang.org/api/idtoken`
   (signature, audience, expiry), and also checks the issuer and that the
   email is verified, which that library does not do.
3. The user is found or created by their Google `sub`, never by email.
4. The server answers with its own token: an HS256 JWT with `iss: kaquiz`
   and `sub: <user id>`, valid 7 days. There is no refresh token; when it
   expires, the app returns to the sign-in screen.

If Google's keys cannot be fetched, the server answers 503 with
`Retry-After` instead of rejecting the user.

### Data

SQL lives in `internal/db/migrations` (goose format) and
`internal/db/queries`. sqlc generates typed Go from them into
`internal/store`. Most business rules are database constraints, which the
handlers map to status codes:

| Rule | Enforced by | HTTP |
|---|---|---|
| Emails are unique, ignoring case | `users_email_lower_key` | 409 on first sign-in |
| No invite to oneself | `invites_not_self` | 400 |
| One pending invite per pair, in either direction | `invites_pair_key` | 409 |
| No invite between friends | `invites_not_friends` (a trigger) | 409 |
| Coordinates in range | `locations_*_range` | 400 |

The friends check is a trigger rather than a `NOT EXISTS` in the insert: an
invite sent while the pair's request is being accepted would otherwise see a
snapshot without the new friendship and slip through. A test reproduces that
race.

Tables:

- `users`, including the `proximity_alerts` and `share_day` settings.
- `invites` holds pending requests only. Accepting deletes the row and
  creates the friendship in one statement; declining deletes it.
- `friendships` stores each pair once, with `user_low < user_high`.
- `locations` keeps only each user's **last** position.
- `day_stops` holds the day history as stops, not as raw points (see
  below).
- `pings` and `ping_limits`: one row per wave, and one row per pair for the
  one-a-minute limit.

### Day history

Storing a point every 5 seconds would mean 17,000 rows per user per day.
Instead, `POST /locations` updates `day_stops` in the same SQL statement as
the last position:

- while the new point is within 150 m of where the latest stop started, that
  stop's `last_seen_at` moves forward;
- otherwise a new stop starts at the point;
- stops last seen more than 24 hours ago are deleted.

This happens only when the user's `share_day` is on, and a trigger erases the
stops when it is turned off. `GET /friends/{id}/history` returns the latest
stop and the earlier ones that lasted at least 5 minutes; shorter ones were
on the way somewhere.

### Pings

"One ping per friend per minute" must hold when two requests arrive at once.
`SendPing` upserts the pair's `ping_limits` row only if the last ping is more
than a minute old, and inserts the ping from that upsert's result, in one
statement. The row lock makes concurrent requests wait, so exactly one of
them succeeds; a test sends ten at once.

## App (`app/`)

### Structure

- `lib/core/api/` holds the single HTTP client (`ApiClient`): base URL,
  `Authorization: Bearer` header, JSON decoding, and `ApiException` for every
  failure, with `statusCode == null` meaning the server could not be reached.
- `lib/features/<feature>/` holds `data/` (repositories that call the API,
  and controllers that hold state), `models/` and `ui/`.
- State lives in `ChangeNotifier` controllers that screens listen to. There
  is no state-management package.
- Dependencies (repositories, location services) are built once in
  `main.dart` and passed down as `AppServices`, so tests replace them with
  fakes.

### Session

`AuthController` restores the stored token at launch; `TokenStore` keeps it
in the platform's secure storage (`flutter_secure_storage`). Any 401 signs
the user out. After sign-in, onboarding asks for the location permission and
the user's name, once per session.

### Location

- `location_service.dart` puts `geolocator` behind two interfaces:
  `LocationPermissions` (permission, whether the location service is on,
  opening the right settings) and `PositionSource` (the current position
  with its accuracy).
- `LocationHeartbeat` sends the position every 5 seconds while the app is in
  the foreground. It starts and stops with the app's lifecycle, never asks
  for permission itself, sends nothing without a fix, and waits longer after
  each failure, up to 60 seconds, so a server outage is not hammered. Its
  status (sending, refused, location off, no fix, offline) is shown on the
  map and in the profile.

### Home and polling

`HomeShell` holds the five tabs and the controllers they share. Between the
app showing and hiding it polls, every 5 seconds:

- `GET /friends` (`FriendsController`), which feeds the map, the Amis tab
  and the proximity alerts;
- `GET /pings` (`PingsController`), asking only for pings newer than the last
  one seen, by the server's clock.

Requests (`InvitesController`) reload when the app returns to the foreground
and when the Demandes tab opens, and feed its badge.

### Map

`flutter_map` draws OpenStreetMap tiles, or CARTO's light and dark basemaps
when a key is given. Each friend with a position is a pin: coloured while
online (a position under a minute old), grey when stale, labelled with the
position's age. A friend who never sent a position is listed below the map
but has no pin. Tapping a pin opens the friend's sheet: status, distance,
time, wave, day, remove.

### Proximity alerts

`ProximityWatcher` compares the friend list with the user's own position:
an online friend within 500 m raises an alert, at most once an hour per
friend. It raises nothing when the user's own position is coarser than
500 m, since the distance would mean little.

### Day history

`DayHistoryScreen` shows a friend's stops on a map, numbered in the order of
the day, and in a list. The server returns no place names; the app asks the
phone's own geocoder (`geocoding` package), and caches the answers for the
session.

## Tests

- **Server:** handler tests with fakes, plus database tests for every
  constraint mapping, the invite race, the ping limit under concurrency and
  the day history. `make test` runs them against a throwaway database.
- **App:** unit tests for controllers and formatting, and widget tests for
  every screen, against `FakeInvitesServer`, an in-memory fake of the API
  plugged into `ApiClient` through `http`'s `MockClient`. Location, secure
  storage and Google Sign-In sit behind interfaces with fakes.
