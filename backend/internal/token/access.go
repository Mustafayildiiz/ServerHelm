package token

import (
	"errors"
	"fmt"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

var (
	// ErrInvalid means the access token is malformed or not signed by this backend.
	ErrInvalid = errors.New("invalid access token")
	// ErrExpired means the access token is genuine but past its expiry.
	ErrExpired = errors.New("expired access token")
)

// Claims identifies the user and session family behind an access token.
type Claims struct {
	UserID   uuid.UUID
	FamilyID uuid.UUID
}

type jwtClaims struct {
	Family string `json:"fam"`
	jwt.RegisteredClaims
}

// AccessTokens issues and verifies HS256 JWT access tokens.
type AccessTokens struct {
	secret []byte
	ttl    time.Duration
	clk    clock.Clock
	parser *jwt.Parser
}

// NewAccessTokens returns an AccessTokens; an empty secret is rejected.
func NewAccessTokens(secret string, ttl time.Duration, clk clock.Clock) (*AccessTokens, error) {
	if secret == "" {
		return nil, errors.New("JWT_SECRET is required")
	}
	if ttl <= 0 {
		return nil, errors.New("ACCESS_TOKEN_TTL must be positive")
	}
	return &AccessTokens{
		secret: []byte(secret),
		ttl:    ttl,
		clk:    clk,
		parser: jwt.NewParser(
			jwt.WithValidMethods([]string{jwt.SigningMethodHS256.Alg()}),
			jwt.WithExpirationRequired(),
			jwt.WithTimeFunc(clk.Now),
		),
	}, nil
}

// TTL returns the access token lifetime.
func (a *AccessTokens) TTL() time.Duration {
	return a.ttl
}

// Issue signs an access token for c.
func (a *AccessTokens) Issue(c Claims) (string, error) {
	now := a.clk.Now()
	signed, err := jwt.NewWithClaims(jwt.SigningMethodHS256, jwtClaims{
		Family: c.FamilyID.String(),
		RegisteredClaims: jwt.RegisteredClaims{
			Subject:   c.UserID.String(),
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(now.Add(a.ttl)),
		},
	}).SignedString(a.secret)
	if err != nil {
		return "", fmt.Errorf("sign access token: %w", err)
	}
	return signed, nil
}

// Parse verifies raw and returns its claims, ErrExpired, or ErrInvalid.
// The signature is checked before the expiry, so ErrExpired implies a genuine token.
func (a *AccessTokens) Parse(raw string) (Claims, error) {
	var claims jwtClaims
	_, err := a.parser.ParseWithClaims(raw, &claims, func(*jwt.Token) (any, error) {
		return a.secret, nil
	})
	if errors.Is(err, jwt.ErrTokenExpired) {
		return Claims{}, ErrExpired
	}
	if err != nil {
		return Claims{}, ErrInvalid
	}
	userID, err := uuid.Parse(claims.Subject)
	if err != nil {
		return Claims{}, ErrInvalid
	}
	familyID, err := uuid.Parse(claims.Family)
	if err != nil {
		return Claims{}, ErrInvalid
	}
	return Claims{UserID: userID, FamilyID: familyID}, nil
}
