import 'account.dart';
import 'enums.dart';
import 'json.dart';

class Member {
  const Member({
    required this.userId,
    required this.displayName,
    required this.email,
    required this.role,
    required this.permittedServiceCount,
    required this.canEdit,
    required this.joinedAt,
  });

  factory Member.fromJson(Json json) => Member(
    userId: json.string('user_id'),
    displayName: json.string('display_name'),
    email: json.string('email'),
    role: Role.parse(json.string('role')),
    permittedServiceCount: json.integer('permitted_service_count'),
    canEdit: json.boolean('can_edit'),
    joinedAt: json.time('joined_at'),
  );

  final String userId;
  final String displayName;
  final String email;
  final Role role;
  final int permittedServiceCount;

  /// Whether the signed-in user may change or remove this member.
  final bool canEdit;
  final DateTime joinedAt;
}

class ServicePermission {
  const ServicePermission({
    required this.serviceId,
    required this.serviceName,
    required this.canStart,
    required this.canStop,
    required this.canRestart,
    required this.canLogs,
  });

  factory ServicePermission.fromJson(Json json) => ServicePermission(
    serviceId: json.string('service_id'),
    serviceName: json.string('service_name'),
    canStart: json.boolean('can_start'),
    canStop: json.boolean('can_stop'),
    canRestart: json.boolean('can_restart'),
    canLogs: json.boolean('can_logs'),
  );

  final String serviceId;
  final String serviceName;
  final bool canStart;
  final bool canStop;
  final bool canRestart;
  final bool canLogs;

  ServicePermission copyWith({
    bool? canStart,
    bool? canStop,
    bool? canRestart,
    bool? canLogs,
  }) => ServicePermission(
    serviceId: serviceId,
    serviceName: serviceName,
    canStart: canStart ?? this.canStart,
    canStop: canStop ?? this.canStop,
    canRestart: canRestart ?? this.canRestart,
    canLogs: canLogs ?? this.canLogs,
  );

  /// Item of the `PUT` body, which has no name.
  Map<String, Object?> toJson() => {
    'service_id': serviceId,
    'can_start': canStart,
    'can_stop': canStop,
    'can_restart': canRestart,
    'can_logs': canLogs,
  };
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
