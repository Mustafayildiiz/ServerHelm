package service

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/authz"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/token"
)

const (
	inviteCodeLength = 12

	auditInviteCreated = "invite.created"
	auditInviteRevoked = "invite.revoked"
	auditTargetInvite  = "invite"
)

// InviteOptions describes a new invite.
type InviteOptions struct {
	Role          authz.Role
	ExpiresInDays int
	MaxUses       int
}

// NewInvite is an invite together with its secret, which is never shown again.
type NewInvite struct {
	repository.ListUsableInvitesRow
	Code string // formatted for people
	URL  string // carries the same secret
}

// InvitePreview is what an invited user sees before they accept.
type InvitePreview struct {
	repository.GetInviteByCodeRow
	AlreadyMember bool
}

// ListInvites returns the invites of the server that can still be used, newest first.
func (m *Members) ListInvites(ctx context.Context, userID, serverID uuid.UUID) ([]repository.ListUsableInvitesRow, error) {
	if err := m.auth.Can(ctx, userID, serverID, authz.MemberManage, nil); err != nil {
		return nil, err
	}
	invites, err := m.store.ListUsableInvites(ctx, repository.ListUsableInvitesParams{ServerID: serverID, Now: m.clk.Now()})
	if err != nil {
		return nil, fmt.Errorf("load invites: %w", err)
	}
	return invites, nil
}

// CreateInvite returns a new invite for a preset that the actor may give.
func (m *Members) CreateInvite(ctx context.Context, actor Actor, serverID uuid.UUID, opts InviteOptions) (NewInvite, error) {
	code, err := token.NewCode(inviteCodeLength)
	if err != nil {
		return NewInvite{}, err
	}
	var created repository.ListUsableInvitesRow
	err = m.manage(ctx, actor, serverID, func(q *repository.Queries, manager authz.Manager) error {
		if !manager.MayAssign(opts.Role) {
			return apperr.New(apperr.CodeRoleCeiling)
		}
		now := m.clk.Now()
		id, err := q.CreateInvite(ctx, repository.CreateInviteParams{
			ServerID: serverID, Role: string(opts.Role), CodeHash: m.codes.Hash(code),
			ExpiresAt: now.Add(time.Duration(opts.ExpiresInDays) * 24 * time.Hour), MaxUses: int32(opts.MaxUses),
			CreatedBy: actor.UserID, CreatedAt: now,
		})
		if err != nil {
			return fmt.Errorf("create invite: %w", err)
		}
		invites, err := q.ListUsableInvites(ctx, repository.ListUsableInvitesParams{ServerID: serverID, ID: &id, Now: now})
		if err != nil {
			return fmt.Errorf("load invite: %w", err)
		}
		if len(invites) != 1 {
			return errors.New("the new invite is not usable")
		}
		created = invites[0]
		return recordInvite(ctx, q, m.audit, actor, serverID, id, auditInviteCreated, map[string]any{
			"role": created.Role, "expires_at": created.ExpiresAt.UTC(), "max_uses": created.MaxUses,
		})
	})
	if err != nil {
		return NewInvite{}, err
	}
	formatted := token.FormatCode(code)
	return NewInvite{ListUsableInvitesRow: created, Code: formatted, URL: m.baseURL + "/davet/" + formatted}, nil
}

// RevokeInvite makes an invite useless. One that can no longer be used anyway stays
// as it is and leaves no audit record.
func (m *Members) RevokeInvite(ctx context.Context, actor Actor, serverID, inviteID uuid.UUID) error {
	return m.manage(ctx, actor, serverID, func(q *repository.Queries, _ authz.Manager) error {
		_, err := q.LockInvite(ctx, repository.LockInviteParams{ID: inviteID, ServerID: serverID})
		if errors.Is(err, pgx.ErrNoRows) {
			return apperr.ErrNotFound
		}
		if err != nil {
			return fmt.Errorf("lock invite: %w", err)
		}
		return m.revokeInvites(ctx, q, actor, repository.RevokeInvitesParams{ServerID: serverID, ID: &inviteID})
	})
}

// revokeInvitesOf revokes what a member who may no longer invite has handed out.
func (m *Members) revokeInvitesOf(ctx context.Context, q *repository.Queries, actor Actor, serverID, userID uuid.UUID) error {
	return m.revokeInvites(ctx, q, actor, repository.RevokeInvitesParams{ServerID: serverID, CreatedBy: &userID})
}

func (m *Members) revokeInvites(ctx context.Context, q *repository.Queries, actor Actor, arg repository.RevokeInvitesParams) error {
	arg.Now = m.clk.Now()
	return revokeInvites(ctx, q, m.audit, actor, arg)
}

func revokeInvites(ctx context.Context, q *repository.Queries, audit *Audit, actor Actor, arg repository.RevokeInvitesParams) error {
	revoked, err := q.RevokeInvites(ctx, arg)
	if err != nil {
		return fmt.Errorf("revoke invites: %w", err)
	}
	for _, invite := range revoked {
		if err := recordInvite(ctx, q, audit, actor, arg.ServerID, invite.ID, auditInviteRevoked, map[string]any{
			"role": invite.Role, "used_count": invite.UsedCount, "max_uses": invite.MaxUses,
		}); err != nil {
			return err
		}
	}
	return nil
}

// PreviewInvite shows what accepting the code would do.
func (m *Members) PreviewInvite(ctx context.Context, userID uuid.UUID, code string) (InvitePreview, error) {
	invite, err := m.inviteByCode(ctx, code)
	if err != nil {
		return InvitePreview{}, err
	}
	if err := checkUsable(m.clk.Now(), invite.RevokedAt, invite.ExpiresAt, invite.UsedCount, invite.MaxUses); err != nil {
		return InvitePreview{}, err
	}
	already, err := isMember(ctx, m.auth, userID, invite.ServerID)
	if err != nil {
		return InvitePreview{}, err
	}
	return InvitePreview{GetInviteByCodeRow: invite, AlreadyMember: already}, nil
}

// AcceptInvite makes the actor a member of the invite's server, with the permissions
// that the preset has now.
func (m *Members) AcceptInvite(ctx context.Context, actor Actor, code string) (ServerDetails, error) {
	found, err := m.inviteByCode(ctx, code)
	if err != nil {
		return ServerDetails{}, err
	}
	var joined ServerDetails
	err = m.store.InTx(ctx, func(q *repository.Queries) error {
		// The server first, as everywhere else. Its lock also keeps the inviter's
		// permissions still, and the invite is read again under its own lock.
		if _, err := lockServer(ctx, q, found.ServerID); errors.Is(err, apperr.ErrNotFound) {
			return apperr.New(apperr.CodeInviteNotFound)
		} else if err != nil {
			return err
		}
		if _, err := lockActiveUser(ctx, q, actor.UserID); err != nil {
			return err
		}
		invite, err := q.LockInvite(ctx, repository.LockInviteParams{ID: found.ID, ServerID: found.ServerID})
		if err != nil {
			return fmt.Errorf("lock invite: %w", err)
		}
		now := m.clk.Now()
		if err := checkUsable(now, invite.RevokedAt, invite.ExpiresAt, invite.UsedCount, invite.MaxUses); err != nil {
			return err
		}
		already, err := isMember(ctx, authz.New(q), actor.UserID, found.ServerID)
		if err != nil {
			return err
		}
		if already {
			return apperr.New(apperr.CodeAlreadyMember)
		}
		presets, err := authz.New(q).Presets(ctx)
		if err != nil {
			return err
		}
		memberID, err := q.CreateServerMember(ctx, repository.CreateServerMemberParams{
			ServerID: found.ServerID, UserID: actor.UserID, Role: invite.Role, InvitedBy: &invite.CreatedBy, CreatedAt: now,
		})
		if err != nil {
			return fmt.Errorf("create membership: %w", err)
		}
		if err := createServerWideGrants(ctx, q, memberID, presets[authz.Role(invite.Role)]); err != nil {
			return err
		}
		if err := q.UseInvite(ctx, invite.ID); err != nil {
			return fmt.Errorf("count invite use: %w", err)
		}
		member, err := loadTarget(ctx, q, found.ServerID, actor.UserID)
		if err != nil {
			return err
		}
		if err := m.recordMember(ctx, q, actor, found.ServerID, actor.UserID, auditMemberJoined, map[string]any{
			"member_name": member.DisplayName, "role": member.Role,
		}); err != nil {
			return err
		}
		joined, err = serverDetails(ctx, q, actor.UserID, found.ServerID)
		return err
	})
	if err != nil {
		return ServerDetails{}, err
	}
	return joined, nil
}

func (m *Members) inviteByCode(ctx context.Context, code string) (repository.GetInviteByCodeRow, error) {
	invite, err := m.store.GetInviteByCode(ctx, m.codes.Hash(token.NormalizeCode(code)))
	if errors.Is(err, pgx.ErrNoRows) {
		return repository.GetInviteByCodeRow{}, apperr.New(apperr.CodeInviteNotFound)
	}
	if err != nil {
		return repository.GetInviteByCodeRow{}, fmt.Errorf("load invite: %w", err)
	}
	return invite, nil
}

// checkUsable says why an invite can no longer be used. Unlike pairing codes,
// invites may tell the reason: nobody guesses a code of this length.
func checkUsable(now time.Time, revokedAt *time.Time, expiresAt time.Time, usedCount, maxUses int32) error {
	switch {
	case revokedAt != nil:
		return apperr.New(apperr.CodeInviteRevoked)
	case !now.Before(expiresAt):
		return apperr.New(apperr.CodeInviteExpired)
	case usedCount >= maxUses:
		return apperr.New(apperr.CodeInviteExhausted)
	default:
		return nil
	}
}

func isMember(ctx context.Context, auth *authz.Authorizer, userID, serverID uuid.UUID) (bool, error) {
	_, err := auth.Membership(ctx, userID, serverID)
	if errors.Is(err, apperr.ErrNotFound) {
		return false, nil
	}
	return err == nil, err
}

func recordInvite(ctx context.Context, q *repository.Queries, audit *Audit, actor Actor, serverID, inviteID uuid.UUID, action string, metadata map[string]any) error {
	return audit.Record(ctx, q, AuditSuccess, AuditEntry{
		Actor: &actor, ServerID: &serverID, Action: action,
		TargetType: auditTargetInvite, TargetID: &inviteID, Metadata: metadata,
	})
}
