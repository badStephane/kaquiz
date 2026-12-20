// Package config reads the server's settings from the environment.
package config

import (
	"errors"
	"fmt"
	"strconv"
)

const (
	defaultPort = "8080"
	maxPort     = 65535
)

// Config holds the settings the server needs at startup.
type Config struct {
	DatabaseURL string
	Port        string
}

// Load reads the configuration through getenv (os.Getenv in production) and
// fails fast on a missing or invalid value.
func Load(getenv func(string) string) (Config, error) {
	cfg := Config{
		DatabaseURL: getenv("DATABASE_URL"),
		Port:        getenv("PORT"),
	}
	if cfg.DatabaseURL == "" {
		return Config{}, errors.New("DATABASE_URL is required")
	}
	if cfg.Port == "" {
		cfg.Port = defaultPort
	}
	if n, err := strconv.Atoi(cfg.Port); err != nil || n < 1 || n > maxPort {
		return Config{}, fmt.Errorf("PORT must be a number between 1 and %d, got %q", maxPort, cfg.Port)
	}
	return cfg, nil
}
