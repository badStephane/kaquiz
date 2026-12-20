# Settings for `make run`: copy .env.example to .env (git-ignored) and fill
# in JWT_SECRET and GOOGLE_CLIENT_IDS.
-include .env
export

# Local defaults match docker-compose.yml; override them from the environment.
DATABASE_URL      ?= postgres://kaquiz:kaquiz@localhost:5433/kaquiz?sslmode=disable
# Tests create and drop their own database, so this points at the server's
# maintenance database rather than at kaquiz.
TEST_DATABASE_URL ?= postgres://kaquiz:kaquiz@localhost:5433/postgres?sslmode=disable

COMPOSE := docker compose -f ../docker-compose.yml

.PHONY: db-up db-down generate check-generated vet test run

db-up:
	$(COMPOSE) up -d --wait postgres

db-down:
	$(COMPOSE) down

generate:
	sqlc generate

# Fails if internal/store is out of date with the SQL files.
check-generated:
	sqlc diff

vet:
	go vet ./...

test:
	TEST_DATABASE_URL='$(TEST_DATABASE_URL)' go test ./...

run:
	go run ./cmd/api
