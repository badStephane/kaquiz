package config

import (
	"reflect"
	"testing"
)

// validEnv returns a complete environment, with overrides applied. An empty
// override removes the variable.
func validEnv(overrides map[string]string) func(string) string {
	vars := map[string]string{
		"DATABASE_URL":      "postgres://db",
		"JWT_SECRET":        "0123456789abcdef0123456789abcdef",
		"GOOGLE_CLIENT_IDS": "android.apps.googleusercontent.com",
	}
	for k, v := range overrides {
		vars[k] = v
	}
	return func(key string) string { return vars[key] }
}

func TestLoadReadsRequiredSettingsAndDefaultPort(t *testing.T) {
	cfg, err := Load(validEnv(nil))

	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	want := Config{
		DatabaseURL:     "postgres://db",
		Port:            defaultPort,
		JWTSecret:       "0123456789abcdef0123456789abcdef",
		GoogleClientIDs: []string{"android.apps.googleusercontent.com"},
	}
	if !reflect.DeepEqual(cfg, want) {
		t.Fatalf("got %+v, want %+v", cfg, want)
	}
}

func TestLoadReadsPort(t *testing.T) {
	cfg, err := Load(validEnv(map[string]string{"PORT": "9000"}))

	if err != nil || cfg.Port != "9000" {
		t.Fatalf("got %+v, err %v", cfg, err)
	}
}

func TestLoadSplitsGoogleClientIDs(t *testing.T) {
	cfg, err := Load(validEnv(map[string]string{"GOOGLE_CLIENT_IDS": " android.id , ios.id,, "}))

	if err != nil || !reflect.DeepEqual(cfg.GoogleClientIDs, []string{"android.id", "ios.id"}) {
		t.Fatalf("got %q, err %v", cfg.GoogleClientIDs, err)
	}
}

func TestLoadRejectsMissingRequiredSettings(t *testing.T) {
	for _, key := range []string{"DATABASE_URL", "JWT_SECRET", "GOOGLE_CLIENT_IDS"} {
		if _, err := Load(validEnv(map[string]string{key: ""})); err == nil {
			t.Errorf("want an error when %s is missing", key)
		}
	}
}

func TestLoadRejectsGoogleClientIDsWithOnlySeparators(t *testing.T) {
	if _, err := Load(validEnv(map[string]string{"GOOGLE_CLIENT_IDS": " , ,"})); err == nil {
		t.Fatal("want an error")
	}
}

func TestLoadRejectsInvalidPort(t *testing.T) {
	for _, port := range []string{"abc", "0", "70000"} {
		if _, err := Load(validEnv(map[string]string{"PORT": port})); err == nil {
			t.Errorf("PORT=%q: want an error", port)
		}
	}
}
