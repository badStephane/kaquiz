package auth

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"testing"

	"google.golang.org/api/idtoken"
)

const (
	androidClientID = "android.apps.googleusercontent.com"
	iosClientID     = "ios.apps.googleusercontent.com"
)

// fakeValidator accepts any token whose audience is in payloads, standing in
// for Google's signature check.
type fakeValidator struct {
	payloads map[string]*idtoken.Payload // by audience
	err      error
	calls    []string
}

func (f *fakeValidator) Validate(_ context.Context, _ string, audience string) (*idtoken.Payload, error) {
	f.calls = append(f.calls, audience)
	if f.err != nil {
		return nil, f.err
	}
	p, ok := f.payloads[audience]
	if !ok {
		return nil, errors.New("idtoken: audience provided does not match aud claim in the JWT")
	}
	return p, nil
}

func googlePayload(audience string, claims map[string]any) *idtoken.Payload {
	base := map[string]any{
		"email":          "ana@example.com",
		"email_verified": true,
		"name":           "Ana",
		"picture":        "https://example.com/ana.png",
	}
	for k, v := range claims {
		base[k] = v
	}
	return &idtoken.Payload{Issuer: "https://accounts.google.com", Audience: audience, Subject: "sub-ana", Claims: base}
}

func newTestVerifier(t *testing.T, v payloadValidator) *GoogleVerifier {
	t.Helper()
	verifier, err := newGoogleVerifier(v, []string{androidClientID, iosClientID})
	if err != nil {
		t.Fatalf("new verifier: %v", err)
	}
	return verifier
}

func TestVerifyAcceptsTokenForAnyConfiguredClient(t *testing.T) {
	v := &fakeValidator{payloads: map[string]*idtoken.Payload{iosClientID: googlePayload(iosClientID, nil)}}

	got, err := newTestVerifier(t, v).Verify(context.Background(), "token")

	if err != nil {
		t.Fatalf("verify: %v", err)
	}
	want := GoogleIdentity{Subject: "sub-ana", Email: "ana@example.com", Name: "Ana", Picture: "https://example.com/ana.png"}
	if got != want {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}

func TestVerifyAcceptsLegacyIssuerAndStringEmailVerified(t *testing.T) {
	p := googlePayload(androidClientID, map[string]any{"email_verified": "true"})
	p.Issuer = "accounts.google.com"
	v := &fakeValidator{payloads: map[string]*idtoken.Payload{androidClientID: p}}

	if _, err := newTestVerifier(t, v).Verify(context.Background(), "token"); err != nil {
		t.Fatalf("verify: %v", err)
	}
}

func TestVerifyRejectsInvalidTokens(t *testing.T) {
	otherIssuer := googlePayload(androidClientID, nil)
	otherIssuer.Issuer = "https://evil.example.com"
	noSubject := googlePayload(androidClientID, nil)
	noSubject.Subject = ""

	cases := map[string]*fakeValidator{
		"rejected by Google": {err: errors.New("idtoken: invalid signature")},
		"unknown client":     {payloads: map[string]*idtoken.Payload{"web.apps.googleusercontent.com": googlePayload("web", nil)}},
		"other issuer":       {payloads: map[string]*idtoken.Payload{androidClientID: otherIssuer}},
		"no subject":         {payloads: map[string]*idtoken.Payload{androidClientID: noSubject}},
		"no email":           {payloads: map[string]*idtoken.Payload{androidClientID: googlePayload(androidClientID, map[string]any{"email": ""})}},
		"email unverified":   {payloads: map[string]*idtoken.Payload{androidClientID: googlePayload(androidClientID, map[string]any{"email_verified": false})}},
		"verified missing":   {payloads: map[string]*idtoken.Payload{androidClientID: googlePayload(androidClientID, map[string]any{"email_verified": nil})}},
	}
	for name, v := range cases {
		t.Run(name, func(t *testing.T) {
			_, err := newTestVerifier(t, v).Verify(context.Background(), "token")

			if !errors.Is(err, ErrInvalidGoogleToken) {
				t.Fatalf("want ErrInvalidGoogleToken, got %v", err)
			}
		})
	}
}

func TestVerifyReportsGoogleOutageSeparately(t *testing.T) {
	cases := map[string]error{
		"network error":     &url.Error{Op: "Get", URL: "https://www.googleapis.com/oauth2/v3/certs", Err: errors.New("connection refused")},
		"Google 503":        errors.New("idtoken: unable to retrieve cert, got status code 503"),
		"request timed out": fmt.Errorf("fetch certs: %w", context.DeadlineExceeded),
	}
	for name, cause := range cases {
		t.Run(name, func(t *testing.T) {
			v := &fakeValidator{err: cause}

			_, err := newTestVerifier(t, v).Verify(context.Background(), "token")

			if !errors.Is(err, ErrGoogleUnavailable) || errors.Is(err, ErrInvalidGoogleToken) {
				t.Fatalf("want only ErrGoogleUnavailable, got %v", err)
			}
			if len(v.calls) != 1 {
				t.Fatalf("an outage should not be retried for every client id, calls=%v", v.calls)
			}
		})
	}
}

func TestVerifyRejectsEmptyTokenWithoutCallingGoogle(t *testing.T) {
	v := &fakeValidator{}

	_, err := newTestVerifier(t, v).Verify(context.Background(), "")

	if !errors.Is(err, ErrInvalidGoogleToken) || len(v.calls) != 0 {
		t.Fatalf("err=%v calls=%v", err, v.calls)
	}
}

func TestNewGoogleVerifierRequiresAudiences(t *testing.T) {
	// An empty audience would make Google's Validate skip the audience check.
	for _, audiences := range [][]string{nil, {}, {""}, {androidClientID, " "}} {
		if _, err := newGoogleVerifier(&fakeValidator{}, audiences); err == nil {
			t.Errorf("%q: want an error", audiences)
		}
	}
}
