# kaquiz

[![CI](https://github.com/badStephane/kaquiz/actions/workflows/ci.yml/badge.svg)](https://github.com/badStephane/kaquiz/actions/workflows/ci.yml)

A friend tracker: sign in with Google, find friends by email, exchange friend
requests, and see where your friends last were on a map. The app sends its
position every 5 seconds while it is open.

This repository holds both halves of the exercise described in
[docs/exercise.md](docs/exercise.md):

- `server/`: the API, in Go, backed by PostgreSQL. It implements
  [swagger.yml](swagger.yml) (version 1.1.0).
- `app/`: the mobile client, in Flutter, for iOS and Android.

## Features

| Feature | Where in the app |
|---|---|
| Sign in with a Google account (the email identifies the user) | Sign-in screen |
| Find a user by email, send a friend request | **Ajouter** tab |
| Accept or decline requests, see the ones you sent | **Demandes** tab, with a badge |
| Friend list, remove a friend | **Amis** tab, or a friend's sheet on the map |
| Friends' last known positions, with how old each one is | **Carte** tab |
| Position sent every 5 s while the app is in the foreground | Everywhere, shown in **Profil** |
| Alert when an online friend is within 500 m | Any tab |
| "Faire signe": wave at a friend, at most once a minute | Friend sheet, alerts |
| A friend's day: the places they stayed in over the last 24 h | Friend sheet, **Voir sa journée** |
| Name, proximity alerts, day sharing, sign out | **Profil** tab |
| Terms of use and privacy policy, bundled in the app | Under the sign-in button, and in **Profil** |

The app is in French. How the swagger's open points were settled, and why
some things work the way they do, is in [docs/decisions.md](docs/decisions.md).
How the code is organised is in [docs/architecture.md](docs/architecture.md).

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-splash.png" width="200" alt="Opening, at every launch"><br><sub>Opening, at every launch</sub></td>
    <td align="center"><img src="docs/screenshots/02-sign-in.png" width="200" alt="Sign-in"><br><sub>Sign-in</sub></td>
    <td align="center"><img src="docs/screenshots/03-onboarding-location.png" width="200" alt="Onboarding: location"><br><sub>Onboarding: location</sub></td>
    <td align="center"><img src="docs/screenshots/04-onboarding-name.png" width="200" alt="Onboarding: display name"><br><sub>Onboarding: display name</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/05-map.png" width="200" alt="Map: friends and their age"><br><sub>Map: friends and their age</sub></td>
    <td align="center"><img src="docs/screenshots/06-friend-sheet.png" width="200" alt="Friend sheet"><br><sub>Friend sheet</sub></td>
    <td align="center"><img src="docs/screenshots/07-day-history.png" width="200" alt="A friend's day"><br><sub>A friend's day</sub></td>
    <td align="center"><img src="docs/screenshots/15-map-dark.png" width="200" alt="Dark theme"><br><sub>Dark theme</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/08-friends.png" width="200" alt="Amis"><br><sub>Amis</sub></td>
    <td align="center"><img src="docs/screenshots/09-requests.png" width="200" alt="Demandes"><br><sub>Demandes</sub></td>
    <td align="center"><img src="docs/screenshots/10-add-friend.png" width="200" alt="Ajouter: search by email"><br><sub>Ajouter: search by email</sub></td>
    <td align="center"><img src="docs/screenshots/11-profile.png" width="200" alt="Profil"><br><sub>Profil</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/13-wave.png" width="200" alt="A friend waves"><br><sub>A friend waves</sub></td>
    <td align="center"><img src="docs/screenshots/14-proximity.png" width="200" alt="Proximity alert (500 m)"><br><sub>Proximity alert (500 m)</sub></td>
    <td align="center"><img src="docs/screenshots/12-privacy.png" width="200" alt="Privacy policy"><br><sub>Privacy policy</sub></td>
  </tr>
</table>

The people, places and emails are made up: these screens come from
`app/integration_test/screenshots_test.dart`, which runs the app on demo data
(see [Tests](#tests)).

## Requirements

- Go 1.26 or later
- Flutter 3.50 or later (Dart 3.14), with Xcode for iOS or the Android SDK
- Docker, for PostgreSQL 16 (`docker-compose.yml`)
- [sqlc](https://sqlc.dev), only to change the SQL (`make generate`)

## Running it

### 1. The database and the server

```sh
cd server
make db-up                 # PostgreSQL 16 on 127.0.0.1:5433
cp .env.example .env       # then fill in JWT_SECRET and GOOGLE_CLIENT_IDS
make run                   # applies the migrations, serves on :8080
```

`.env` needs two values; the server refuses to start without them:

- `JWT_SECRET`: at least 32 bytes, for example `openssl rand -base64 48`.
- `GOOGLE_CLIENT_IDS`: the OAuth client ids whose Google ID tokens are
  accepted. The app asks Google for a token meant for its web client, so this
  is `1017575695908-se5luafgmtrvgfroco51q1i9trg0p1lt.apps.googleusercontent.com`
  unless you set up your own Google project (below).

### 2. The app

```sh
cd app
flutter pub get
flutter run                # on a simulator or emulator, against localhost:8080
```

- The iOS simulator reaches the server at `localhost:8080`, the Android
  emulator at `10.0.2.2:8080`.
- On a real phone on the same Wi-Fi, pass the computer's address:
  `flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8080`.
- The map uses OpenStreetMap's tiles. For CARTO's light and dark basemaps,
  copy `config/secrets.example.json` to `config/secrets.json` (git-ignored),
  add a key, and add `--dart-define-from-file=config/secrets.json`.

### Google sign-in

The app uses the Google Cloud project the author set up:

- **iOS** works on any simulator or device: the iOS client is tied to the
  bundle id `com.badstephane.kaquiz` only.
- **Android** checks the signing key: the registered Android client holds the
  SHA-1 of the author's debug keystore. On another machine, create an Android
  OAuth client for package `com.badstephane.kaquiz` with your own debug SHA-1
  (`keytool -list -v -keystore ~/.android/debug.keystore -storepass android`).
- While the project's OAuth consent screen is in testing mode, only the
  Google accounts listed as test users can sign in.

To use your own project instead, replace the web client id in
`app/lib/config/env.dart` and `GOOGLE_CLIENT_IDS`, and the iOS client id and
its reversed URL scheme in `app/ios/Runner/Info.plist`.

## Tests

```sh
cd server
make db-up && make test    # unit tests and database tests
make vet
make check-generated       # fails if the generated store is out of date

cd app
flutter analyze
flutter test
```

GitHub Actions runs the same checks on every pull request and on `main`
([.github/workflows/ci.yml](.github/workflows/ci.yml)): gofmt, the generated
code, vet and the server tests with the race detector against PostgreSQL 16,
then `flutter analyze` and `flutter test`.

To retake the screenshots, start an iOS simulator, then from `app/`:

```sh
flutter drive --driver=test_driver/screenshots.dart \
  --target=integration_test/screenshots_test.dart \
  --dart-define-from-file=config/secrets.json -d <simulator id>
sips --resampleWidth 585 ../docs/screenshots/*.png   # halve them for the repo
```

The test drives every screen against a fake server (`integration_test/demo_backend.dart`)
and fake location, with the real map tiles.

The database tests create a throwaway database (`kaquiz_test_<pid>`) on the
server named by `TEST_DATABASE_URL` and drop it afterwards. Without that
variable they are **skipped**, so run them through `make test`, which sets it.

## Repository layout

```
server/
  cmd/api/              entry point: configuration, migrations, HTTP server
  internal/config/      environment variables
  internal/auth/        Google ID token check, the server's own JWT, middleware
  internal/httpapi/     one handler file per swagger resource, and the router
  internal/db/          migrations (goose, embedded) and SQL queries
  internal/store/       Go code generated by sqlc from the SQL (do not edit)
app/lib/
  core/                 HTTP client, error mapping, theme, formatting, widgets
  features/<feature>/   data/ (repositories, controllers), models/, ui/
app/integration_test/   the screenshot walkthrough, on demo data
docs/                   exercise statement, architecture, decisions, screenshots
swagger.yml             the API contract
docker-compose.yml      PostgreSQL for development and tests
```
