// Package service holds the business rules between HTTP handlers and the repository.
package service

import (
	"context"
	"errors"
	"fmt"
	"net/netip"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/mail"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/password"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

// Lifetimes and limits from docs/03-mimari.md and docs/06-kimlik-ve-yetki.md.
const (
	verificationCodeTTL         = 15 * time.Minute
	maxVerificationAttempts     = 5
	passwordResetTTL            = 30 * time.Minute
	loginFailureLimit           = 5
	loginFailureWindow          = 15 * time.Minute
	resetRequestLimit           = 3
	resetRequestWindow          = time.Hour
	codeSendInterval            = time.Minute
	codeSendHourlyLimit         = 5
	deleteFailureLimit          = 5
	deleteFailureWindow         = 15 * time.Minute
	statusDisabled              = "disabled"
	purposeEmailVerify          = "email_verify"
	purposePasswordReset        = "password_reset"
	auditAccountPasswordChanged = "account.password_changed"
	auditAccountPasswordReset   = "account.password_reset"
)

// Background runs work after the request has been answered.
type Background interface {
	Submit(name string, run func(ctx context.Context) error)
}

// AccountsConfig lists the dependencies of Accounts.
type AccountsConfig struct {
	Store           *repository.Store
	Clock           clock.Clock
	AccessTokens    *token.AccessTokens
	Codes           *token.CodeHasher
	Mailer          mail.Sender
	Background      Background
	PublicBaseURL   string
	RefreshTokenTTL time.Duration
}

// Accounts implements registration, sessions, e-mail verification and passwords.
type Accounts struct {
	store      *repository.Store
	clk        clock.Clock
	access     *token.AccessTokens
	codes      *token.CodeHasher
	mailer     mail.Sender
	background Background
	audit      *Audit
	baseURL    string
	refreshTTL time.Duration
	dummyHash  string

	loginFailures  *httpx.RateLimiter
	resetRequests  *httpx.RateLimiter
	codeSends      *httpx.RateLimiter
	codeSendsHours *httpx.RateLimiter
	deleteFailures *httpx.RateLimiter
}

// NewAccounts validates cfg and returns an Accounts service.
func NewAccounts(cfg AccountsConfig) (*Accounts, error) {
	if cfg.PublicBaseURL == "" {
		return nil, errors.New("PUBLIC_BASE_URL is required")
	}
	if cfg.RefreshTokenTTL <= 0 {
		return nil, errors.New("REFRESH_TOKEN_TTL must be positive")
	}
	// Verified against when the account does not exist, so both cases cost the same.
	random, err := token.NewRandom()
	if err != nil {
		return nil, err
	}
	dummyHash, err := password.Hash(random)
	if err != nil {
		return nil, fmt.Errorf("hash dummy password: %w", err)
	}
	return &Accounts{
		store:          cfg.Store,
		clk:            cfg.Clock,
		access:         cfg.AccessTokens,
		codes:          cfg.Codes,
		mailer:         cfg.Mailer,
		background:     cfg.Background,
		audit:          NewAudit(cfg.Store, cfg.Clock),
		baseURL:        strings.TrimRight(cfg.PublicBaseURL, "/"),
		refreshTTL:     cfg.RefreshTokenTTL,
		dummyHash:      dummyHash,
		loginFailures:  httpx.NewRateLimiter(cfg.Clock, loginFailureLimit, loginFailureWindow),
		resetRequests:  httpx.NewRateLimiter(cfg.Clock, resetRequestLimit, resetRequestWindow),
		codeSends:      httpx.NewRateLimiter(cfg.Clock, 1, codeSendInterval),
		codeSendsHours: httpx.NewRateLimiter(cfg.Clock, codeSendHourlyLimit, time.Hour),
		deleteFailures: httpx.NewRateLimiter(cfg.Clock, deleteFailureLimit, deleteFailureWindow),
	}, nil
}

// Principal is the authenticated caller of a request.
type Principal struct {
	User     repository.User
	FamilyID uuid.UUID
}

// EmailVerified reports whether the caller has verified their e-mail address.
func (p Principal) EmailVerified() bool {
	return p.User.EmailVerifiedAt != nil
}

// Authenticate resolves an access token to its user. The user row is read on
// every request so that disabling an account takes effect immediately.
func (a *Accounts) Authenticate(ctx context.Context, accessToken string) (Principal, error) {
	claims, err := a.access.Parse(accessToken)
	if errors.Is(err, token.ErrExpired) {
		return Principal{}, apperr.New(apperr.CodeTokenExpired)
	}
	if err != nil {
		return Principal{}, apperr.ErrUnauthorized
	}
	user, err := a.store.GetUserByID(ctx, claims.UserID)
	if errors.Is(err, pgx.ErrNoRows) {
		return Principal{}, apperr.ErrUnauthorized
	}
	if err != nil {
		return Principal{}, fmt.Errorf("load user: %w", err)
	}
	if user.Status == statusDisabled {
		return Principal{}, apperr.New(apperr.CodeAccountDisabled)
	}
	return Principal{User: user, FamilyID: claims.FamilyID}, nil
}

// UpdateDisplayName changes the caller's display name.
func (a *Accounts) UpdateDisplayName(ctx context.Context, userID uuid.UUID, name string) (repository.User, error) {
	user, err := a.store.SetUserDisplayName(ctx, repository.SetUserDisplayNameParams{ID: userID, DisplayName: name})
	if errors.Is(err, pgx.ErrNoRows) {
		return repository.User{}, apperr.New(apperr.CodeAccountDisabled)
	}
	if err != nil {
		return repository.User{}, fmt.Errorf("update display name: %w", err)
	}
	return user, nil
}

// VerifyEmail checks the 6-digit code. Verifying an already verified address
// succeeds, so a repeated tap in the app is harmless.
func (a *Accounts) VerifyEmail(ctx context.Context, userID uuid.UUID, code string) (repository.User, error) {
	var user repository.User
	// Set instead of returned from the closure: a wrong attempt must be committed.
	var rejected error
	err := a.store.InTx(ctx, func(q *repository.Queries) error {
		var err error
		if user, err = q.LockUser(ctx, userID); err != nil {
			return fmt.Errorf("lock user: %w", err)
		}
		if user.EmailVerifiedAt != nil {
			return nil
		}
		now := a.clk.Now()
		stored, err := q.GetActiveUserToken(ctx, repository.GetActiveUserTokenParams{UserID: userID, Purpose: purposeEmailVerify})
		if errors.Is(err, pgx.ErrNoRows) {
			rejected = apperr.New(apperr.CodeCodeExpired)
			return nil
		}
		if err != nil {
			return fmt.Errorf("load verification code: %w", err)
		}
		if !now.Before(stored.ExpiresAt) || stored.Attempts >= maxVerificationAttempts {
			rejected = apperr.New(apperr.CodeCodeExpired)
			return nil
		}
		if !a.codes.Matches(code, stored.TokenHash) {
			rejected = apperr.New(apperr.CodeCodeIncorrect)
			if err := q.IncrementUserTokenAttempts(ctx, stored.ID); err != nil {
				return fmt.Errorf("count wrong code: %w", err)
			}
			return nil
		}
		if err := invalidateTokens(ctx, q, userID, purposeEmailVerify, now); err != nil {
			return err
		}
		if user, err = q.SetUserEmailVerified(ctx, repository.SetUserEmailVerifiedParams{ID: userID, Now: &now}); err != nil {
			return fmt.Errorf("mark e-mail verified: %w", err)
		}
		return nil
	})
	if err != nil {
		return repository.User{}, err
	}
	if rejected != nil {
		return repository.User{}, rejected
	}
	return user, nil
}

// ResendVerification sends a new code and invalidates the previous one.
func (a *Accounts) ResendVerification(ctx context.Context, userID uuid.UUID) error {
	_, err := a.renewVerification(ctx, userID, func(*repository.Queries, *repository.User) error { return nil })
	return err
}

// ChangeEmail corrects the address of an unverified account and sends a new code to it.
func (a *Accounts) ChangeEmail(ctx context.Context, userID uuid.UUID, email string) (repository.User, error) {
	email = normalizeEmail(email)
	return a.renewVerification(ctx, userID, func(q *repository.Queries, user *repository.User) error {
		updated, err := q.SetUserEmail(ctx, repository.SetUserEmailParams{ID: userID, Email: email})
		if isUniqueViolation(err) {
			return apperr.New(apperr.CodeEmailTaken)
		}
		if err != nil {
			return fmt.Errorf("change e-mail: %w", err)
		}
		// A reset link also verifies the address, so one mailed to the old
		// address must not be able to verify the new one.
		if err := invalidateTokens(ctx, q, userID, purposePasswordReset, a.clk.Now()); err != nil {
			return err
		}
		*user = updated
		return nil
	})
}

// renewVerification applies change and issues a new code in one transaction,
// then mails the code to the resulting address.
func (a *Accounts) renewVerification(
	ctx context.Context,
	userID uuid.UUID,
	change func(q *repository.Queries, user *repository.User) error,
) (repository.User, error) {
	current, err := a.store.GetUserByID(ctx, userID)
	if err != nil {
		return repository.User{}, fmt.Errorf("load user: %w", err)
	}
	if current.EmailVerifiedAt != nil {
		return repository.User{}, apperr.New(apperr.CodeEmailAlreadyVerified)
	}
	if err := a.reserveCodeSend(userID); err != nil {
		return repository.User{}, err
	}

	var user repository.User
	var code string
	err = a.store.InTx(ctx, func(q *repository.Queries) error {
		var err error
		if user, err = lockActiveUser(ctx, q, userID); err != nil {
			return err
		}
		if user.EmailVerifiedAt != nil {
			return apperr.New(apperr.CodeEmailAlreadyVerified)
		}
		if err := change(q, &user); err != nil {
			return err
		}
		code, err = a.createVerificationCode(ctx, q, userID)
		return err
	})
	if err != nil {
		a.refundCodeSend(userID) // no code left the building
		return repository.User{}, err
	}
	a.mailVerificationCode(user.Email, code)
	return user, nil
}

func (a *Accounts) reserveCodeSend(userID uuid.UUID) error {
	key := userID.String()
	if ok, retryAfter := a.codeSends.Allow(key); !ok {
		return apperr.RateLimited(retryAfter)
	}
	if ok, retryAfter := a.codeSendsHours.Allow(key); !ok {
		a.codeSends.Refund(key)
		return apperr.RateLimited(retryAfter)
	}
	return nil
}

func (a *Accounts) refundCodeSend(userID uuid.UUID) {
	a.codeSends.Refund(userID.String())
	a.codeSendsHours.Refund(userID.String())
}

func (a *Accounts) createVerificationCode(ctx context.Context, q *repository.Queries, userID uuid.UUID) (string, error) {
	code, err := token.NewNumericCode()
	if err != nil {
		return "", err
	}
	if err := a.replaceUserToken(ctx, q, userID, purposeEmailVerify, a.codes.Hash(code), verificationCodeTTL); err != nil {
		return "", err
	}
	return code, nil
}

// replaceUserToken stores a new token and invalidates unused ones with the same purpose.
func (a *Accounts) replaceUserToken(ctx context.Context, q *repository.Queries, userID uuid.UUID, purpose, hash string, ttl time.Duration) error {
	now := a.clk.Now()
	if err := invalidateTokens(ctx, q, userID, purpose, now); err != nil {
		return err
	}
	if err := q.CreateUserToken(ctx, repository.CreateUserTokenParams{
		UserID: userID, Purpose: purpose, TokenHash: hash, ExpiresAt: now.Add(ttl), CreatedAt: now,
	}); err != nil {
		return fmt.Errorf("create %s token: %w", purpose, err)
	}
	return nil
}

// mailVerificationCode must be called after commit; a delivery failure is only
// logged, because the user can ask for a new code.
func (a *Accounts) mailVerificationCode(email, code string) {
	a.background.Submit("send verification code", func(ctx context.Context) error {
		msg, err := mail.VerificationCode(email, code)
		if err != nil {
			return err
		}
		return a.mailer.Send(ctx, msg)
	})
}

func invalidateTokens(ctx context.Context, q *repository.Queries, userID uuid.UUID, purpose string, now time.Time) error {
	if err := q.InvalidateUserTokens(ctx, repository.InvalidateUserTokensParams{UserID: userID, Purpose: purpose, Now: now}); err != nil {
		return fmt.Errorf("invalidate %s tokens: %w", purpose, err)
	}
	return nil
}

// auditAccount records an account event in the caller's transaction.
func (a *Accounts) auditAccount(ctx context.Context, q *repository.Queries, userID uuid.UUID, action string, ip *netip.Addr) error {
	return a.audit.Record(ctx, q, AuditSuccess, AuditEntry{Actor: &Actor{UserID: userID, IP: ip}, Action: action})
}

func normalizeEmail(email string) string {
	return strings.ToLower(strings.TrimSpace(email))
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23505"
}
