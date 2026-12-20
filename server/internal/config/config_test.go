package config

import "testing"

func envFrom(vars map[string]string) func(string) string {
	return func(key string) string { return vars[key] }
}

func TestLoadUsesDefaultPort(t *testing.T) {
	cfg, err := Load(envFrom(map[string]string{"DATABASE_URL": "postgres://db"}))

	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if cfg.DatabaseURL != "postgres://db" || cfg.Port != defaultPort {
		t.Fatalf("got %+v", cfg)
	}
}

func TestLoadReadsPort(t *testing.T) {
	cfg, err := Load(envFrom(map[string]string{"DATABASE_URL": "postgres://db", "PORT": "9000"}))

	if err != nil || cfg.Port != "9000" {
		t.Fatalf("got %+v, err %v", cfg, err)
	}
}

func TestLoadRejectsMissingDatabaseURL(t *testing.T) {
	if _, err := Load(envFrom(map[string]string{})); err == nil {
		t.Fatal("want an error when DATABASE_URL is missing")
	}
}

func TestLoadRejectsInvalidPort(t *testing.T) {
	for _, port := range []string{"abc", "0", "70000"} {
		_, err := Load(envFrom(map[string]string{"DATABASE_URL": "postgres://db", "PORT": port}))
		if err == nil {
			t.Errorf("PORT=%q: want an error", port)
		}
	}
}
