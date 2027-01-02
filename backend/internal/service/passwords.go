package service

import (
	"context"
	"errors"
	"fmt"
	"net/netip"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/mail"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/password"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

// RequestPasswordReset schedules a reset e-mail. Everything that depends on
// whether the account exists happens in the background, so neither the response
// nor its timing reveals it.
func (a *Accounts) RequestPasswordReset(email string) error {
	email = normalizeEmail(email)
	if ok, retryAfter := a.resetRequests.Allow(email); !ok {
		return apperr.RateLimited(retryAfter)
	}
	a.background.Submit("send password reset", func(ctx context.Context) error {
		return a.sendPasswordReset(ctx, email)
	})
	return nil
}

func (a *Accounts) sendPasswordReset(ctx context.Context, email string) error {
	user, err := a.store.GetUserByEmail(ctx, email)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("load user: %w", err)
	}
	raw, err := token.NewRandom()
	if err != nil {
		return err
	}
	send := false
	err = a.store.InTx(ctx, func(q *repository.Queries) error {
		locked, err := q.LockUser(ctx, user.ID)
		if err != nil {
			return fmt.Errorf("lock user: %w", err)
		}
		if locked.Status == statusDisabled || locked.Email != email {
			return nil
		}
		send = true
		return a.replaceUserToken(ctx, q, user.ID, purposePasswordReset, token.Hash(raw), passwordResetTTL)
	})
	if err != nil || !send {
		return err
	}
	msg, err := mail.PasswordReset(email, a.baseURL+"/sifirla/"+raw)
	if err != nil {
		return err
	}
	return a.mailer.Send(ctx, msg)
}

// ResetPassword sets a new password with a single-use link token, closes every
// session, and marks the address verified because the link proves access to it. The
// phones get no more pushes until somebody signs in on them again.
func (a *Accounts) ResetPassword(ctx context.Context, rawToken, newPassword string, ip *netip.Addr) error {
	invalid := apperr.New(apperr.CodeResetLinkInvalid)
	lookup := repository.GetUserTokenByHashParams{Purpose: purposePasswordReset, TokenHash: token.Hash(rawToken)}
	usable := func(t repository.UserToken) bool {
		return t.UsedAt == nil && a.clk.Now().Before(t.ExpiresAt)
	}

	// Checked before hashing so that bogus tokens stay cheap.
	stored, err := a.store.GetUserTokenByHash(ctx, lookup)
	if errors.Is(err, pgx.ErrNoRows) {
		return invalid
	}
	if err != nil {
		return fmt.Errorf("load reset token: %w", err)
	}
	if !usable(stored) {
		return invalid
	}
	hash, err := password.Hash(newPassword)
	if err != nil {
		return fmt.Errorf("hash password: %w", err)
	}

	return a.store.InTx(ctx, func(q *repository.Queries) error {
		user, err := q.LockUser(ctx, stored.UserID)
		if err != nil {
			return fmt.Errorf("lock user: %w", err)
		}
		current, err := q.GetUserTokenByHash(ctx, lookup)
		if errors.Is(err, pgx.ErrNoRows) { // the account was deleted meanwhile
			return invalid
		}
		if err != nil {
			return fmt.Errorf("reload reset token: %w", err)
		}
		if !usable(current) || user.Status == statusDisabled {
			return invalid
		}
		now := a.clk.Now()
		if err := a.replacePassword(ctx, q, user.ID, hash); err != nil {
			return err
		}
		if err := invalidateTokens(ctx, q, user.ID, purposeEmailVerify, now); err != nil {
			return err
		}
		if _, err := q.SetUserEmailVerified(ctx, repository.SetUserEmailVerifiedParams{ID: user.ID, Now: &now}); err != nil {
			return fmt.Errorf("mark e-mail verified: %w", err)
		}
		if err := q.RevokeAllRefreshTokens(ctx, repository.RevokeAllRefreshTokensParams{UserID: user.ID, Now: now}); err != nil {
			return fmt.Errorf("revoke sessions: %w", err)
		}
		if err := q.DeleteUserDeviceTokens(ctx, user.ID); err != nil {
			return fmt.Errorf("delete device tokens: %w", err)
		}
		return a.auditAccount(ctx, q, user.ID, auditAccountPasswordReset, ip)
	})
}

// ChangePassword replaces the caller's password and closes their other sessions.
func (a *Accounts) ChangePassword(ctx context.Context, p Principal, currentPassword, newPassword string, ip *netip.Addr) error {
	wrong := apperr.WithMessage(apperr.CodeInvalidCredentials, "Mevcut parola hatalı.")

	ok, err := password.Verify(currentPassword, p.User.PasswordHash)
	if err != nil {
		return fmt.Errorf("verify password: %w", err)
	}
	if !ok {
		return wrong
	}
	hash, err := password.Hash(newPassword)
	if err != nil {
		return fmt.Errorf("hash password: %w", err)
	}

	return a.store.InTx(ctx, func(q *repository.Queries) error {
		user, err := q.LockUser(ctx, p.User.ID)
		if err != nil {
			return fmt.Errorf("lock user: %w", err)
		}
		if user.PasswordHash != p.User.PasswordHash { // changed since it was verified
			return wrong
		}
		if err := a.replacePassword(ctx, q, user.ID, hash); err != nil {
			return err
		}
		if err := q.RevokeOtherRefreshFamilies(ctx, repository.RevokeOtherRefreshFamiliesParams{
			UserID: user.ID, KeepFamilyID: p.FamilyID, Now: a.clk.Now(),
		}); err != nil {
			return fmt.Errorf("revoke other sessions: %w", err)
		}
		return a.auditAccount(ctx, q, user.ID, auditAccountPasswordChanged, ip)
	})
}

// replacePassword stores hash and cancels outstanding reset links.
func (a *Accounts) replacePassword(ctx context.Context, q *repository.Queries, userID uuid.UUID, hash string) error {
	if err := q.SetUserPassword(ctx, repository.SetUserPasswordParams{ID: userID, PasswordHash: hash}); err != nil {
		return fmt.Errorf("set password: %w", err)
	}
	return invalidateTokens(ctx, q, userID, purposePasswordReset, a.clk.Now())
}
