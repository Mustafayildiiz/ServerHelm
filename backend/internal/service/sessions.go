package service

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/password"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

const maxDeviceLabel = 100

// Session is a freshly issued token pair.
type Session struct {
	AccessToken  string
	ExpiresIn    time.Duration
	RefreshToken string
	User         repository.User
}

// Register creates an unverified account, signs it in and mails a verification code.
func (a *Accounts) Register(ctx context.Context, displayName, email, plainPassword string) (Session, error) {
	hash, err := password.Hash(plainPassword)
	if err != nil {
		return Session{}, fmt.Errorf("hash password: %w", err)
	}

	var session Session
	var code string
	err = a.store.InTx(ctx, func(q *repository.Queries) error {
		user, err := q.CreateUser(ctx, repository.CreateUserParams{
			Email: normalizeEmail(email), PasswordHash: hash, DisplayName: displayName, Now: a.clk.Now(),
		})
		if isUniqueViolation(err) {
			return apperr.New(apperr.CodeEmailTaken)
		}
		if err != nil {
			return fmt.Errorf("create user: %w", err)
		}
		if code, err = a.createVerificationCode(ctx, q, user.ID); err != nil {
			return err
		}
		session, err = a.issueSession(ctx, q, user, uuid.New(), pgtype.Text{})
		return err
	})
	if err != nil {
		return Session{}, err
	}
	// The registration mail counts as a code send and starts the 60 s wait.
	_ = a.reserveCodeSend(session.User.ID)
	a.mailVerificationCode(session.User.Email, code)
	return session, nil
}

// Login checks the credentials and starts a new session family.
func (a *Accounts) Login(ctx context.Context, email, plainPassword, deviceLabel string) (Session, error) {
	email = normalizeEmail(email)
	// Reserve first and refund unless the credentials were wrong, so parallel
	// guesses cannot slip past the limit.
	if ok, retryAfter := a.loginFailures.Allow(email); !ok {
		return Session{}, apperr.RateLimited(retryAfter)
	}
	session, err := a.login(ctx, email, plainPassword, deviceLabel)
	if !errors.Is(err, apperr.New(apperr.CodeInvalidCredentials)) {
		a.loginFailures.Refund(email)
	}
	return session, err
}

func (a *Accounts) login(ctx context.Context, email, plainPassword, deviceLabel string) (Session, error) {
	invalid := apperr.New(apperr.CodeInvalidCredentials)

	user, err := a.store.GetUserByEmail(ctx, email)
	if errors.Is(err, pgx.ErrNoRows) {
		_, _ = password.Verify(plainPassword, a.dummyHash)
		return Session{}, invalid
	}
	if err != nil {
		return Session{}, fmt.Errorf("load user: %w", err)
	}
	ok, err := password.Verify(plainPassword, user.PasswordHash)
	if err != nil {
		return Session{}, fmt.Errorf("verify password: %w", err)
	}
	if !ok {
		return Session{}, invalid
	}

	var session Session
	err = a.store.InTx(ctx, func(q *repository.Queries) error {
		locked, err := q.LockUser(ctx, user.ID)
		if err != nil {
			return fmt.Errorf("lock user: %w", err)
		}
		if locked.PasswordHash != user.PasswordHash { // changed since it was verified
			return invalid
		}
		if locked.Status == statusDisabled {
			return apperr.New(apperr.CodeAccountDisabled)
		}
		now := a.clk.Now()
		locked, err = q.SetUserLastLogin(ctx, repository.SetUserLastLoginParams{ID: user.ID, Now: &now})
		if err != nil {
			return fmt.Errorf("update last login: %w", err)
		}
		session, err = a.issueSession(ctx, q, locked, uuid.New(), cleanText(deviceLabel, maxDeviceLabel))
		return err
	})
	if err != nil {
		return Session{}, err
	}
	return session, nil
}

// Refresh rotates a refresh token. Presenting an already revoked token revokes
// its whole family, because either the client or a thief holds a stale copy.
func (a *Accounts) Refresh(ctx context.Context, refreshToken string) (Session, error) {
	invalid := apperr.New(apperr.CodeRefreshInvalid)

	found, err := a.store.GetRefreshTokenByHash(ctx, token.Hash(refreshToken))
	if errors.Is(err, pgx.ErrNoRows) {
		return Session{}, invalid
	}
	if err != nil {
		return Session{}, fmt.Errorf("load refresh token: %w", err)
	}

	var session Session
	// Set instead of returned from the closure: the family revocation must be committed.
	var rejected error
	err = a.store.InTx(ctx, func(q *repository.Queries) error {
		user, err := q.LockUser(ctx, found.UserID)
		if err != nil {
			return fmt.Errorf("lock user: %w", err)
		}
		// Read again under the lock; a parallel refresh may have used it.
		current, err := q.GetRefreshTokenByHash(ctx, found.TokenHash)
		if errors.Is(err, pgx.ErrNoRows) {
			return invalid
		}
		if err != nil {
			return fmt.Errorf("reload refresh token: %w", err)
		}
		now := a.clk.Now()
		if current.RevokedAt != nil {
			rejected = invalid
			if err := q.RevokeRefreshFamily(ctx, repository.RevokeRefreshFamilyParams{FamilyID: current.FamilyID, Now: now}); err != nil {
				return fmt.Errorf("revoke reused family: %w", err)
			}
			return nil
		}
		if !now.Before(current.ExpiresAt) {
			return invalid
		}
		if user.Status == statusDisabled {
			return apperr.New(apperr.CodeAccountDisabled)
		}
		if err := q.RevokeRefreshToken(ctx, repository.RevokeRefreshTokenParams{ID: current.ID, Now: now}); err != nil {
			return fmt.Errorf("revoke rotated token: %w", err)
		}
		session, err = a.issueSession(ctx, q, user, current.FamilyID, current.DeviceLabel)
		return err
	})
	if err != nil {
		return Session{}, err
	}
	if rejected != nil {
		return Session{}, rejected
	}
	return session, nil
}

// Logout ends the session family of refreshToken and forgets the device's push
// token. An unknown refresh token is not an error.
func (a *Accounts) Logout(ctx context.Context, refreshToken, fcmToken string) error {
	found, err := a.store.GetRefreshTokenByHash(ctx, token.Hash(refreshToken))
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("load refresh token: %w", err)
	}
	return a.store.InTx(ctx, func(q *repository.Queries) error {
		if _, err := q.LockUser(ctx, found.UserID); err != nil {
			return fmt.Errorf("lock user: %w", err)
		}
		if err := q.RevokeRefreshFamily(ctx, repository.RevokeRefreshFamilyParams{FamilyID: found.FamilyID, Now: a.clk.Now()}); err != nil {
			return fmt.Errorf("revoke family: %w", err)
		}
		if fcmToken == "" || strings.ContainsRune(fcmToken, 0) {
			return nil
		}
		if err := q.DeleteUserDeviceToken(ctx, repository.DeleteUserDeviceTokenParams{UserID: found.UserID, FcmToken: fcmToken}); err != nil {
			return fmt.Errorf("delete device token: %w", err)
		}
		return nil
	})
}

func (a *Accounts) issueSession(ctx context.Context, q *repository.Queries, user repository.User, familyID uuid.UUID, label pgtype.Text) (Session, error) {
	refresh, err := token.NewRandom()
	if err != nil {
		return Session{}, err
	}
	now := a.clk.Now()
	if err := q.CreateRefreshToken(ctx, repository.CreateRefreshTokenParams{
		UserID: user.ID, FamilyID: familyID, TokenHash: token.Hash(refresh), DeviceLabel: label,
		ExpiresAt: now.Add(a.refreshTTL), CreatedAt: now,
	}); err != nil {
		return Session{}, fmt.Errorf("create refresh token: %w", err)
	}
	access, err := a.access.Issue(token.Claims{UserID: user.ID, FamilyID: familyID})
	if err != nil {
		return Session{}, err
	}
	return Session{AccessToken: access, ExpiresIn: a.access.TTL(), RefreshToken: refresh, User: user}, nil
}

// cleanText makes informational client text storable instead of rejecting the
// request over it. Empty text is stored as NULL.
func cleanText(text string, maxRunes int) pgtype.Text {
	text = strings.TrimSpace(strings.ReplaceAll(text, "\x00", ""))
	if r := []rune(text); len(r) > maxRunes {
		text = string(r[:maxRunes])
	}
	return optionalText(text)
}
