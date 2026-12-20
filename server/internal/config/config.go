// Package config reads the server's settings from the environment.
package config

import (
	"errors"
	"fmt"
	"strconv"
	"strings"
)

const (
	defaultPort = "8080"
	maxPort     = 65535
)

// Config holds the settings the server needs at startup.
type Config struct {
	DatabaseURL string
	Port        string
	// JWTSecret signs the access tokens. Its minimum length is checked by
	// auth.NewTokenIssuer.
	JWTSecret string
	// GoogleClientIDs are the OAuth client ids whose Google ID tokens are
	// accepted, e.g. the Android and iOS apps'.
	GoogleClientIDs []string
}

// Load reads the configuration through getenv (os.Getenv in production) and
// fails fast on a missing or invalid value.
func Load(getenv func(string) string) (Config, error) {
	cfg := Config{
		DatabaseURL:     getenv("DATABASE_URL"),
		Port:            getenv("PORT"),
		JWTSecret:       getenv("JWT_SECRET"),
		GoogleClientIDs: splitList(getenv("GOOGLE_CLIENT_IDS")),
	}
	if cfg.DatabaseURL == "" {
		return Config{}, errors.New("DATABASE_URL is required")
	}
	if cfg.JWTSecret == "" {
		return Config{}, errors.New("JWT_SECRET is required")
	}
	if len(cfg.GoogleClientIDs) == 0 {
		return Config{}, errors.New("GOOGLE_CLIENT_IDS is required (comma-separated OAuth client ids)")
	}
	if cfg.Port == "" {
		cfg.Port = defaultPort
	}
	if n, err := strconv.Atoi(cfg.Port); err != nil || n < 1 || n > maxPort {
		return Config{}, fmt.Errorf("PORT must be a number between 1 and %d, got %q", maxPort, cfg.Port)
	}
	return cfg, nil
}

// splitList parses a comma-separated value, dropping blank entries.
func splitList(value string) []string {
	var items []string
	for item := range strings.SplitSeq(value, ",") {
		if item = strings.TrimSpace(item); item != "" {
			items = append(items, item)
		}
	}
	return items
}
