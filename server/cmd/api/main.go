// Command api runs the Friend Tracker HTTP API described in swagger.yml.
package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/badStephane/kaquiz/server/internal/auth"
	"github.com/badStephane/kaquiz/server/internal/config"
	"github.com/badStephane/kaquiz/server/internal/db"
	"github.com/badStephane/kaquiz/server/internal/httpapi"
	"github.com/badStephane/kaquiz/server/internal/store"
)

const (
	readHeaderTimeout = 5 * time.Second
	// Bodies are small JSON, so a slow sender is cut off quickly.
	readTimeout     = 10 * time.Second
	writeTimeout    = 15 * time.Second
	idleTimeout     = 60 * time.Second
	shutdownTimeout = 10 * time.Second
	// There is no refresh endpoint: when the token expires, the app signs in
	// again with Google, which can happen silently.
	accessTokenTTL = 7 * 24 * time.Hour
)

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	err := run(ctx, os.Getenv)
	stop()
	if err != nil {
		slog.Error("server stopped", "error", err)
		os.Exit(1)
	}
}

// run starts the server and blocks until ctx is cancelled, then shuts down.
func run(ctx context.Context, getenv func(string) string) error {
	cfg, err := config.Load(getenv)
	if err != nil {
		return err
	}
	google, tokens, err := newAuth(ctx, cfg)
	if err != nil {
		return err
	}
	pool, err := db.Connect(ctx, cfg.DatabaseURL)
	if err != nil {
		return err
	}
	defer pool.Close()
	if err := db.Migrate(ctx, pool); err != nil {
		return err
	}
	queries := store.New(pool)
	handler := httpapi.NewRouter(httpapi.Deps{Google: google, Users: queries, Accounts: queries, Invites: queries, Locations: queries, Friends: queries, Pings: queries, History: queries, Tokens: tokens})

	srv := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           handler,
		ReadHeaderTimeout: readHeaderTimeout,
		ReadTimeout:       readTimeout,
		WriteTimeout:      writeTimeout,
		IdleTimeout:       idleTimeout,
	}
	serveErr := make(chan error, 1)
	go func() { serveErr <- srv.ListenAndServe() }()
	slog.Info("listening", "port", cfg.Port)

	select {
	case err := <-serveErr:
		return fmt.Errorf("listen: %w", err)
	case <-ctx.Done():
	}
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil && !errors.Is(err, http.ErrServerClosed) {
		return fmt.Errorf("shutdown: %w", err)
	}
	return nil
}

// newAuth builds the sign-in services. It runs before the database is
// reached, so a bad secret or client id fails startup straight away.
func newAuth(ctx context.Context, cfg config.Config) (*auth.GoogleVerifier, *auth.TokenIssuer, error) {
	google, err := auth.NewGoogleVerifier(ctx, cfg.GoogleClientIDs)
	if err != nil {
		return nil, nil, err
	}
	tokens, err := auth.NewTokenIssuer(cfg.JWTSecret, accessTokenTTL)
	if err != nil {
		return nil, nil, err
	}
	return google, tokens, nil
}
