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

func TestRunFailsWhenDatabaseIsUnreachable(t *testing.T) {
	err := run(context.Background(), envFrom(map[string]string{"DATABASE_URL": unreachableDB}))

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
	go func() { done <- run(ctx, envFrom(map[string]string{"DATABASE_URL": dbURL, "PORT": port})) }()
	waitUntilServing(t, port)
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

	err = run(context.Background(), envFrom(map[string]string{"DATABASE_URL": dbURL, "PORT": port}))

	if err == nil || !strings.Contains(err.Error(), "listen") {
		t.Fatalf("want a listen error, got %v", err)
	}
}
