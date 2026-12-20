package main

import (
	"context"
	"net"
	"net/http"
	"os"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/badStephane/kaquiz/server/internal/testdb"
)

const (
	bootTimeout = 5 * time.Second
	stopTimeout = 10 * time.Second
	// Port 1 is reserved and never runs Postgres.
	unreachableDB = "postgres://kaquiz:kaquiz@127.0.0.1:1/kaquiz?sslmode=disable&connect_timeout=2"
)

func envFrom(vars map[string]string) func(string) string {
	return func(key string) string { return vars[key] }
}

// serverEnv is a complete environment for the database at dbURL.
func serverEnv(dbURL, port string) func(string) string {
	return envFrom(map[string]string{
		"DATABASE_URL":      dbURL,
		"PORT":              port,
		"JWT_SECRET":        "0123456789abcdef0123456789abcdef",
		"GOOGLE_CLIENT_IDS": "android.apps.googleusercontent.com",
	})
}

// testDatabase returns the URL of a fresh database, dropped after the test.
func testDatabase(t *testing.T, prefix string) string {
	t.Helper()
	adminURL := os.Getenv(testdb.EnvVar)
	if adminURL == "" {
		t.Skip("TEST_DATABASE_URL is not set; run `make db-up test` from server/")
	}
	dbURL, drop, err := testdb.Create(context.Background(), adminURL, prefix)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		if err := drop(); err != nil {
			t.Error(err)
		}
	})
	return dbURL
}

func freePort(t *testing.T) string {
	t.Helper()
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("find a free port: %v", err)
	}
	defer l.Close()
	return strconv.Itoa(l.Addr().(*net.TCPAddr).Port)
}

func waitUntilServing(t *testing.T, port string) {
	t.Helper()
	deadline := time.Now().Add(bootTimeout)
	for time.Now().Before(deadline) {
		resp, err := http.Get("http://127.0.0.1:" + port + "/")
		if err == nil {
			resp.Body.Close()
			return
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatalf("server not serving on port %s within %s", port, bootTimeout)
}

func TestRunFailsWithoutDatabaseURL(t *testing.T) {
	err := run(context.Background(), envFrom(map[string]string{}))

	if err == nil || !strings.Contains(err.Error(), "DATABASE_URL") {
		t.Fatalf("want a DATABASE_URL error, got %v", err)
	}
}

func TestRunFailsWithShortJWTSecretBeforeReachingDatabase(t *testing.T) {
	env := envFrom(map[string]string{
		"DATABASE_URL":      unreachableDB,
		"JWT_SECRET":        "too-short",
		"GOOGLE_CLIENT_IDS": "android.apps.googleusercontent.com",
	})

	err := run(context.Background(), env)

	if err == nil || !strings.Contains(err.Error(), "JWT secret") {
		t.Fatalf("want a JWT secret error, got %v", err)
	}
}

func TestRunFailsWhenDatabaseIsUnreachable(t *testing.T) {
	err := run(context.Background(), serverEnv(unreachableDB, ""))

	if err == nil || !strings.Contains(err.Error(), "reach database") {
		t.Fatalf("want a reach error, got %v", err)
	}
}

func TestRunServesUntilCancelledThenStopsCleanly(t *testing.T) {
	dbURL := testDatabase(t, "kaquiz_main_serve")
	port := freePort(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	done := make(chan error, 1)
	go func() { done <- run(ctx, serverEnv(dbURL, port)) }()
	waitUntilServing(t, port)

	// The auth route is wired: an empty body is a client error, not a 404.
	resp, err := http.Post("http://127.0.0.1:"+port+"/api/auth", "application/json", strings.NewReader(`{}`))
	if err != nil {
		t.Fatalf("POST /api/auth: %v", err)
	}
	resp.Body.Close()
	if resp.StatusCode != http.StatusBadRequest {
		t.Fatalf("POST /api/auth: want 400, got %d", resp.StatusCode)
	}
	cancel()

	select {
	case err := <-done:
		if err != nil {
			t.Fatalf("want a clean stop, got %v", err)
		}
	case <-time.After(stopTimeout):
		t.Fatalf("server did not stop within %s", stopTimeout)
	}
}

func TestRunFailsWhenPortIsTaken(t *testing.T) {
	dbURL := testDatabase(t, "kaquiz_main_port")
	taken, err := net.Listen("tcp", ":0")
	if err != nil {
		t.Fatalf("occupy a port: %v", err)
	}
	defer taken.Close()
	port := strconv.Itoa(taken.Addr().(*net.TCPAddr).Port)

	err = run(context.Background(), serverEnv(dbURL, port))

	if err == nil || !strings.Contains(err.Error(), "listen") {
		t.Fatalf("want a listen error, got %v", err)
	}
}
