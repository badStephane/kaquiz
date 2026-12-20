package auth

import (
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

const testSecret = "0123456789abcdef0123456789abcdef" // 32 bytes

func newTestIssuer(t *testing.T) *TokenIssuer {
	t.Helper()
	issuer, err := NewTokenIssuer(testSecret, time.Hour)
	if err != nil {
		t.Fatalf("new issuer: %v", err)
	}
	return issuer
}

func TestIssuedTokenParsesBackToUserID(t *testing.T) {
	issuer := newTestIssuer(t)

	token, err := issuer.Issue(42)
	if err != nil {
		t.Fatalf("issue: %v", err)
	}
	userID, err := issuer.Parse(token)

	if err != nil || userID != 42 {
		t.Fatalf("want user 42, got %d (err %v)", userID, err)
	}
}

func TestNewTokenIssuerRejectsShortSecret(t *testing.T) {
	_, err := NewTokenIssuer(strings.Repeat("x", MinSecretLength-1), time.Hour)

	if err == nil {
		t.Fatal("want an error for a short secret")
	}
}

func TestNewTokenIssuerRejectsNonPositiveTTL(t *testing.T) {
	if _, err := NewTokenIssuer(testSecret, 0); err == nil {
		t.Fatal("want an error for a zero TTL")
	}
}

func TestParseRejectsExpiredToken(t *testing.T) {
	issuer := newTestIssuer(t)
	token, err := issuer.Issue(42)
	if err != nil {
		t.Fatalf("issue: %v", err)
	}
	issuer.now = func() time.Time { return time.Now().Add(2 * time.Hour) }

	_, err = issuer.Parse(token)

	if !errors.Is(err, ErrInvalidAccessToken) {
		t.Fatalf("want ErrInvalidAccessToken, got %v", err)
	}
}

func TestParseRejectsTokenSignedWithAnotherSecret(t *testing.T) {
	other, err := NewTokenIssuer(strings.Repeat("y", MinSecretLength), time.Hour)
	if err != nil {
		t.Fatalf("new issuer: %v", err)
	}
	token, err := other.Issue(42)
	if err != nil {
		t.Fatalf("issue: %v", err)
	}

	_, err = newTestIssuer(t).Parse(token)

	if !errors.Is(err, ErrInvalidAccessToken) {
		t.Fatalf("want ErrInvalidAccessToken, got %v", err)
	}
}

func TestParseRejectsUnsignedToken(t *testing.T) {
	claims := jwt.RegisteredClaims{
		Issuer:    accessTokenIssuer,
		Subject:   "42",
		ExpiresAt: jwt.NewNumericDate(time.Now().Add(time.Hour)),
	}
	token, err := jwt.NewWithClaims(jwt.SigningMethodNone, claims).SignedString(jwt.UnsafeAllowNoneSignatureType)
	if err != nil {
		t.Fatalf("sign: %v", err)
	}

	_, err = newTestIssuer(t).Parse(token)

	if !errors.Is(err, ErrInvalidAccessToken) {
		t.Fatalf("want ErrInvalidAccessToken, got %v", err)
	}
}

func TestParseRejectsBadClaims(t *testing.T) {
	cases := map[string]jwt.RegisteredClaims{
		"other issuer":    {Issuer: "someone-else", Subject: "42"},
		"no subject":      {Issuer: accessTokenIssuer},
		"non-numeric sub": {Issuer: accessTokenIssuer, Subject: "abc"},
		"zero sub":        {Issuer: accessTokenIssuer, Subject: "0"},
	}
	for name, claims := range cases {
		t.Run(name, func(t *testing.T) {
			claims.ExpiresAt = jwt.NewNumericDate(time.Now().Add(time.Hour))
			token, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString([]byte(testSecret))
			if err != nil {
				t.Fatalf("sign: %v", err)
			}

			_, err = newTestIssuer(t).Parse(token)

			if !errors.Is(err, ErrInvalidAccessToken) {
				t.Fatalf("want ErrInvalidAccessToken, got %v", err)
			}
		})
	}
}

func TestParseRejectsTokenWithoutExpiry(t *testing.T) {
	claims := jwt.RegisteredClaims{Issuer: accessTokenIssuer, Subject: "42"}
	token, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString([]byte(testSecret))
	if err != nil {
		t.Fatalf("sign: %v", err)
	}

	_, err = newTestIssuer(t).Parse(token)

	if !errors.Is(err, ErrInvalidAccessToken) {
		t.Fatalf("want ErrInvalidAccessToken, got %v", err)
	}
}

func TestParseRejectsGarbage(t *testing.T) {
	for _, token := range []string{"", "not-a-jwt", "a.b.c"} {
		if _, err := newTestIssuer(t).Parse(token); !errors.Is(err, ErrInvalidAccessToken) {
			t.Errorf("%q: want ErrInvalidAccessToken, got %v", token, err)
		}
	}
}
