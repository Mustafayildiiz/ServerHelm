import 'package:flutter/foundation.dart';

import 'account.dart';
import 'enums.dart';
import 'json.dart';

class Member {
  const Member({
    required this.userId,
    required this.displayName,
    required this.email,
    required this.role,
    required this.customized,
    required this.canEdit,
    required this.joinedAt,
  });

  factory Member.fromJson(Json json) => Member(
    userId: json.string('user_id'),
    displayName: json.string('display_name'),
    email: json.string('email'),
    role: Role.parse(json.string('role')),
    customized: json.boolean('customized'),
    canEdit: json.boolean('can_edit'),
    joinedAt: json.time('joined_at'),
  );

  final String userId;
  final String displayName;
  final String email;

  /// The preset the member started from. It is a name only: what the member may do is in
  /// [MemberPermissions].
  final Role role;

  /// Whether the permissions differ from those of the preset.
  final bool customized;

  /// Whether the signed-in user may change or remove this member.
  final bool canEdit;
  final DateTime joinedAt;
}

/// What a member may do with one permission code. The code stays a text, so that a code of
/// a newer backend is sent back as it came.
@immutable
class PermissionGrant {
  const PermissionGrant.none(this.code)
    : scope = GrantScope.none,
      serviceIds = const {};

  /// For permissions of a service: every service, also those that come later.
  const PermissionGrant.all(this.code)
    : scope = GrantScope.all,
      serviceIds = const {};

  /// Without any service this is the same as [PermissionGrant.none].
  PermissionGrant.services(this.code, Set<String> services)
    : scope = services.isEmpty ? GrantScope.none : GrantScope.services,
      serviceIds = Set.unmodifiable(services);

  factory PermissionGrant.fromJson(Json json) {
    final code = json.string('code');
    return switch (GrantScope.parse(json.string('scope'))) {
      GrantScope.all => PermissionGrant.all(code),
      GrantScope.services => PermissionGrant.services(
        code,
        json.strings('service_ids').toSet(),
      ),
      GrantScope.none || GrantScope.unknown => PermissionGrant.none(code),
    };
  }

  final String code;
  final GrantScope scope;
  final Set<String> serviceIds;

  bool get isOff => scope == GrantScope.none;
  bool get isAll => scope == GrantScope.all;

  bool allows(String serviceId) => isAll || serviceIds.contains(serviceId);

  /// Whether [other] reaches no further than this one.
  bool covers(PermissionGrant other) =>
      isAll || !other.isAll && serviceIds.containsAll(other.serviceIds);

  Map<String, Object?> toJson() => {
    'code': code,
    'scope': scope.code,
    'service_ids': [...serviceIds],
  };

  @override
  bool operator ==(Object other) =>
      other is PermissionGrant &&
      other.code == code &&
      other.scope == scope &&
      setEquals(other.serviceIds, serviceIds);

  @override
  int get hashCode =>
      Object.hash(code, scope, Object.hashAllUnordered(serviceIds));
}

/// A role as a set of permissions to start from.
class PermissionPreset {
  const PermissionPreset({
    required this.role,
    required this.assignable,
    required this.permissions,
  });

  factory PermissionPreset.fromJson(Json json) => PermissionPreset(
    role: Role.parse(json.string('role')),
    assignable: json.boolean('assignable'),
    permissions: json.strings('permissions').toSet(),
  );

  final Role role;

  /// Whether the signed-in user may choose it.
  final bool assignable;

  /// The codes it switches on, for all services.
  final Set<String> permissions;

  PermissionGrant grantOf(String code) => permissions.contains(code)
      ? PermissionGrant.all(code)
      : PermissionGrant.none(code);
}

class PermissionService {
  const PermissionService({required this.id, required this.name});

  factory PermissionService.fromJson(Json json) =>
      PermissionService(id: json.string('id'), name: json.string('name'));

  final String id;
  final String name;
}

class MemberPermissions {
  const MemberPermissions({
    required this.member,
    required this.grants,
    required this.grantable,
    required this.presets,
    required this.services,
    this.terminal,
  });

  factory MemberPermissions.fromJson(Json json) => MemberPermissions(
    member: json.object('member', Member.fromJson),
    grants: json.list('grants', PermissionGrant.fromJson),
    grantable: json.list('grantable', PermissionGrant.fromJson),
    presets: json.list('presets', PermissionPreset.fromJson),
    services: json.list('services', PermissionService.fromJson),
    terminal: json.objectOrNull('terminal', TerminalGrant.fromJson),
  );

  final Member member;

  /// What the member may do, one entry per code.
  final List<PermissionGrant> grants;

  /// The most that the signed-in user may give to this member.
  final List<PermissionGrant> grantable;
  final List<PermissionPreset> presets;

  /// Every service of the server, by name.
  final List<PermissionService> services;

  /// `null` from an older backend.
  final TerminalGrant? terminal;
}

/// The permission `terminal.open`. It is not in [MemberPermissions.grants], because older
/// versions of the app could not read it there.
class TerminalGrant {
  const TerminalGrant({required this.allowed, required this.canChange});

  factory TerminalGrant.fromJson(Json json) => TerminalGrant(
    allowed: json.boolean('allowed'),
    canChange: json.boolean('can_change'),
  );

  final bool allowed;

  /// Only the owner gives it.
  final bool canChange;
}

class Invite {
  const Invite({
    required this.id,
    required this.role,
    required this.expiresAt,
    required this.maxUses,
    required this.usedCount,
    required this.createdBy,
    required this.createdAt,
  });

  factory Invite.fromJson(Json json) => Invite(
    id: json.string('id'),
    role: Role.parse(json.string('role')),
    expiresAt: json.time('expires_at'),
    maxUses: json.integer('max_uses'),
    usedCount: json.integer('used_count'),
    createdBy: json.object('created_by', UserRef.fromJson),
    createdAt: json.time('created_at'),
  );

  final String id;
  final Role role;
  final DateTime expiresAt;
  final int maxUses;
  final int usedCount;
  final UserRef createdBy;
  final DateTime createdAt;
}

/// Answer to creating an invite, the only place where code and link are readable. Both
/// are secrets, so there is no `toString`.
class CreatedInvite {
  const CreatedInvite({
    required this.invite,
    required this.code,
    required this.url,
  });

  factory CreatedInvite.fromJson(Json json) => CreatedInvite(
    invite: Invite.fromJson(json),
    code: json.string('code'),
    url: json.string('url'),
  );

  final Invite invite;
  final String code;
  final String url;
}

class InvitePreview {
  const InvitePreview({
    required this.serverName,
    required this.role,
    required this.invitedBy,
    required this.expiresAt,
    required this.alreadyMember,
  });

  factory InvitePreview.fromJson(Json json) => InvitePreview(
    serverName: json.string('server_name'),
    role: Role.parse(json.string('role')),
    // docs/11 gives no type for `invited_by`; the backend sends a user reference.
    invitedBy: json.object('invited_by', UserRef.fromJson),
    expiresAt: json.time('expires_at'),
    alreadyMember: json.boolean('already_member'),
  );

  final String serverName;
  final Role role;
  final UserRef invitedBy;
  final DateTime expiresAt;
  final bool alreadyMember;
}
