// Package auth verifies Google sign-in tokens and issues the server's own
// access tokens.
package auth

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"slices"
	"strings"

	"google.golang.org/api/idtoken"
)

var (
	// ErrInvalidGoogleToken means the ID token was not accepted: bad
	// signature, expired, meant for another app, or without a verified email.
	ErrInvalidGoogleToken = errors.New("invalid Google ID token")

	// ErrGoogleUnavailable means the token could not be checked because
	// Google's signing keys could not be fetched. Retrying later may work.
	ErrGoogleUnavailable = errors.New("google sign-in temporarily unavailable")
)

// certFetchFailure is how idtoken reports a non-200 answer from Google's key
// endpoint; it has no error type to match on.
const certFetchFailure = "unable to retrieve cert"

// Google signs ID tokens with either form of its issuer.
var googleIssuers = []string{"accounts.google.com", "https://accounts.google.com"}

// GoogleIdentity is what the server keeps from a verified Google ID token.
type GoogleIdentity struct {
	Subject string // stable account id ("sub")
	Email   string
	Name    string
	Picture string // URL, may be empty
}

// payloadValidator is the part of *idtoken.Validator used here, so tests can
// stand in for Google.
type payloadValidator interface {
	Validate(ctx context.Context, idToken, audience string) (*idtoken.Payload, error)
}

// GoogleVerifier checks Google ID tokens issued to one of the app's OAuth
// clients (typically one each for Android and iOS).
type GoogleVerifier struct {
	validator payloadValidator
	audiences []string
}

// NewGoogleVerifier needs at least one OAuth client id. It makes no network
// call: Google's public keys are fetched, and cached, on first use.
func NewGoogleVerifier(ctx context.Context, clientIDs []string) (*GoogleVerifier, error) {
	validator, err := idtoken.NewValidator(ctx)
	if err != nil {
		return nil, fmt.Errorf("create Google token validator: %w", err)
	}
	return newGoogleVerifier(validator, clientIDs)
}

func newGoogleVerifier(v payloadValidator, clientIDs []string) (*GoogleVerifier, error) {
	// idtoken skips the audience check for an empty audience, so a blank id
	// would accept tokens issued to any app.
	if len(clientIDs) == 0 {
		return nil, errors.New("at least one Google client id is required")
	}
	for _, id := range clientIDs {
		if strings.TrimSpace(id) == "" {
			return nil, errors.New("Google client ids must not be blank")
		}
	}
	return &GoogleVerifier{validator: v, audiences: slices.Clone(clientIDs)}, nil
}

// Verify returns the identity in idToken, or an error wrapping
// ErrInvalidGoogleToken.
func (g *GoogleVerifier) Verify(ctx context.Context, idToken string) (GoogleIdentity, error) {
	if idToken == "" {
		return GoogleIdentity{}, fmt.Errorf("%w: empty token", ErrInvalidGoogleToken)
	}
	payload, err := g.validateForAnyClient(ctx, idToken)
	if err != nil {
		return GoogleIdentity{}, err
	}
	// idtoken checks signature, audience and expiry, but not the issuer.
	if !slices.Contains(googleIssuers, payload.Issuer) {
		return GoogleIdentity{}, fmt.Errorf("%w: unexpected issuer %q", ErrInvalidGoogleToken, payload.Issuer)
	}
	return identityFrom(payload)
}

func (g *GoogleVerifier) validateForAnyClient(ctx context.Context, idToken string) (*idtoken.Payload, error) {
	var lastErr error
	for _, audience := range g.audiences {
		payload, err := g.validator.Validate(ctx, idToken, audience)
		if err == nil {
			return payload, nil
		}
		// idtoken checks the audience before fetching keys, so a fetch
		// failure means this audience matched: no other client will do.
		if isFetchFailure(err) {
			return nil, fmt.Errorf("%w: %v", ErrGoogleUnavailable, err)
		}
		lastErr = err
	}
	return nil, fmt.Errorf("%w: %v", ErrInvalidGoogleToken, lastErr)
}

// isFetchFailure reports whether err came from reaching Google rather than
// from the token itself.
func isFetchFailure(err error) bool {
	var urlErr *url.Error
	return errors.As(err, &urlErr) ||
		errors.Is(err, context.DeadlineExceeded) ||
		errors.Is(err, context.Canceled) ||
		strings.Contains(err.Error(), certFetchFailure)
}

func identityFrom(p *idtoken.Payload) (GoogleIdentity, error) {
	email, _ := p.Claims["email"].(string)
	if p.Subject == "" || email == "" {
		return GoogleIdentity{}, fmt.Errorf("%w: missing subject or email", ErrInvalidGoogleToken)
	}
	if !isTrue(p.Claims["email_verified"]) {
		return GoogleIdentity{}, fmt.Errorf("%w: email not verified", ErrInvalidGoogleToken)
	}
	name, _ := p.Claims["name"].(string)
	picture, _ := p.Claims["picture"].(string)
	return GoogleIdentity{Subject: p.Subject, Email: email, Name: name, Picture: picture}, nil
}

// isTrue accepts the boolean claim, and the "true" string some older Google
// tokens carry.
func isTrue(claim any) bool {
	switch v := claim.(type) {
	case bool:
		return v
	case string:
		return v == "true"
	default:
		return false
	}
}
