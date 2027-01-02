package service

import (
	"context"
	"errors"
	"fmt"
	"slices"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/password"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

const (
	deletedUserName           = "Silinmiş kullanıcı"
	auditAccountDeleted       = "account.deleted"
	auditMemberAccountDeleted = "member.account_deleted"
	// maxDeletionTries bounds how often a deletion starts again because the user joined a
	// server meanwhile.
	maxDeletionTries = 5
)

var errMembershipsChanged = errors.New("memberships changed during the deletion of the account")

// lockActiveUser keeps the account from being deleted until the transaction ends. Whoever
// adds something that belongs to a user calls it first, after lockServer.
func lockActiveUser(ctx context.Context, q *repository.Queries, userID uuid.UUID) (repository.User, error) {
	user, err := q.LockUser(ctx, userID)
	if err != nil {
		return repository.User{}, fmt.Errorf("lock user: %w", err)
	}
	if user.Status == statusDisabled {
		return repository.User{}, apperr.New(apperr.CodeAccountDisabled)
	}
	return user, nil
}

// DeleteAccount deletes the caller's account for good, after they gave their password
// again. Somebody who owns a server has to delete it first.
func (a *Accounts) DeleteAccount(ctx context.Context, p Principal, plainPassword string) error {
	wrong := apperr.WithMessage(apperr.CodeInvalidCredentials, "Parola hatalı.")

	// Reserve first and refund a right password, so that parallel guesses count.
	key := p.User.ID.String()
	if ok, retryAfter := a.deleteFailures.Allow(key); !ok {
		return apperr.RateLimited(retryAfter)
	}
	ok, err := password.Verify(plainPassword, p.User.PasswordHash)
	if err != nil {
		a.deleteFailures.Refund(key)
		return fmt.Errorf("verify password: %w", err)
	}
	if !ok {
		return wrong
	}
	a.deleteFailures.Refund(key)

	return a.deleteAccount(ctx, p.User.ID, func(user repository.User) error {
		if user.PasswordHash != p.User.PasswordHash { // changed since it was verified
			return wrong
		}
		return nil
	})
}

// DeleteAccountAsOperator deletes an account without its password. It is for accounts that
// came back with an old backup, see docs/12-kurulum-ve-yayin.md.
func (a *Accounts) DeleteAccountAsOperator(ctx context.Context, userID uuid.UUID) error {
	err := a.deleteAccount(ctx, userID, func(repository.User) error { return nil })
	if errors.Is(err, pgx.ErrNoRows) {
		return errors.New("no such account")
	}
	return err
}

// deleteAccount removes what identifies the user and keeps the row, because the history of
// other people's servers refers to it: docs/04-veritabani.md. check sees the locked user.
func (a *Accounts) deleteAccount(ctx context.Context, userID uuid.UUID, check func(repository.User) error) error {
	// Nobody knows this password.
	random, err := token.NewRandom()
	if err != nil {
		return err
	}
	hash, err := password.Hash(random)
	if err != nil {
		return fmt.Errorf("hash password: %w", err)
	}
	for range maxDeletionTries {
		err = a.store.InTx(ctx, func(q *repository.Queries) error {
			return a.deleteAccountIn(ctx, q, userID, hash, check)
		})
		if !errors.Is(err, errMembershipsChanged) {
			return err
		}
	}
	return err
}

func (a *Accounts) deleteAccountIn(ctx context.Context, q *repository.Queries, userID uuid.UUID, newHash string, check func(repository.User) error) error {
	before, err := q.ListUserMemberships(ctx, userID)
	if err != nil {
		return fmt.Errorf("list memberships: %w", err)
	}
	for _, m := range before {
		// A server that is gone took its membership along.
		if _, err := lockServer(ctx, q, m.ServerID); err != nil && !errors.Is(err, apperr.ErrNotFound) {
			return err
		}
	}
	user, err := lockActiveUser(ctx, q, userID)
	if err != nil {
		return err
	}
	if err := check(user); err != nil {
		return err
	}
	owned, err := q.CountOwnedServers(ctx, userID)
	if err != nil {
		return fmt.Errorf("count owned servers: %w", err)
	}
	if owned > 0 {
		return apperr.New(apperr.CodeOwnedServersExist)
	}
	// From here on nobody can add anything to the user.
	memberships, err := q.ListUserMemberships(ctx, userID)
	if err != nil {
		return fmt.Errorf("list memberships again: %w", err)
	}
	for _, m := range memberships {
		if !slices.ContainsFunc(before, func(b repository.ListUserMembershipsRow) bool { return b.ServerID == m.ServerID }) {
			return errMembershipsChanged // its server is not locked
		}
	}

	actor := Actor{UserID: userID} // without the address
	for _, m := range memberships {
		if err := a.leaveServer(ctx, q, actor, m); err != nil {
			return err
		}
	}
	for _, step := range []struct {
		name string
		run  func(context.Context, uuid.UUID) error
	}{
		{"delete refresh tokens", q.DeleteUserRefreshTokens},
		{"delete user tokens", q.DeleteUserTokens},
		{"delete device tokens", q.DeleteUserDeviceTokens},
		{"delete notifications", q.DeleteUserNotifications},
		{"delete notification preferences", q.DeleteUserNotificationPreferences},
		{"delete audit logs without a server", q.DeleteServerlessAuditLogs},
		{"clear addresses in audit logs", q.ClearAuditIPs},
	} {
		if err := step.run(ctx, userID); err != nil {
			return fmt.Errorf("%s: %w", step.name, err)
		}
	}
	if err := q.ReplaceAuditMemberName(ctx, repository.ReplaceAuditMemberNameParams{
		UserID: userID, OldName: user.DisplayName, NewName: deletedUserName,
	}); err != nil {
		return fmt.Errorf("replace name in audit logs: %w", err)
	}
	if err := q.AnonymizeUser(ctx, repository.AnonymizeUserParams{
		ID: userID, DisplayName: deletedUserName, Email: userID.String() + "@deleted.invalid", PasswordHash: newHash,
	}); err != nil {
		return fmt.Errorf("anonymize user: %w", err)
	}
	return a.auditAccount(ctx, q, userID, auditAccountDeleted, nil)
}

// leaveServer ends one membership of a user who deletes their account.
func (a *Accounts) leaveServer(ctx context.Context, q *repository.Queries, actor Actor, m repository.ListUserMembershipsRow) error {
	if err := a.audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &m.ServerID, Action: auditMemberAccountDeleted,
		TargetType: auditTargetMember, TargetID: &actor.UserID, Metadata: map[string]any{"role": m.Role},
	}); err != nil {
		return err
	}
	if err := q.DeleteServerMember(ctx, m.ID); err != nil {
		return fmt.Errorf("delete member: %w", err)
	}
	return revokeInvites(ctx, q, a.audit, actor, repository.RevokeInvitesParams{
		ServerID: m.ServerID, CreatedBy: &actor.UserID, Now: a.clk.Now(),
	})
}
