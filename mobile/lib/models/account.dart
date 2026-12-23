import 'enums.dart';
import 'json.dart';

/// The signed-in user.
class User {
  const User({
    required this.id,
    required this.email,
    required this.displayName,
    required this.emailVerified,
    required this.createdAt,
  });

  factory User.fromJson(Json json) => User(
    id: json.string('id'),
    email: json.string('email'),
    displayName: json.string('display_name'),
    emailVerified: json.boolean('email_verified'),
    createdAt: json.time('created_at'),
  );

  final String id;
  final String email;
  final String displayName;
  final bool emailVerified;
  final DateTime createdAt;

  User withEmailVerified(bool value) => User(
    id: id,
    email: email,
    displayName: displayName,
    emailVerified: value,
    createdAt: createdAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'email': email,
    'display_name': displayName,
    'email_verified': emailVerified,
    'created_at': createdAt.toIso8601String(),
  };
}

/// Answer to register, login and refresh. It has no `toString` on purpose: tokens must
/// not reach a log.
class AuthResponse {
  const AuthResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  factory AuthResponse.fromJson(Json json) => AuthResponse(
    accessToken: json.string('access_token'),
    refreshToken: json.string('refresh_token'),
    user: json.object('user', User.fromJson),
  );

  final String accessToken;
  final String refreshToken;
  final User user;
}

/// A user named inside another object.
class UserRef {
  const UserRef({required this.id, required this.displayName});

  factory UserRef.fromJson(Json json) =>
      UserRef(id: json.string('id'), displayName: json.string('display_name'));

  final String id;
  final String displayName;
}

class NotificationPreference {
  const NotificationPreference({
    required this.pushEnabled,
    required this.alertKinds,
    required this.quietStart,
    required this.quietEnd,
    required this.timezone,
  });

  factory NotificationPreference.fromJson(Json json) => NotificationPreference(
    pushEnabled: json.boolean('push_enabled'),
    alertKinds: json.strings('alert_kinds').toSet(),
    quietStart: json.stringOrNull('quiet_start'),
    quietEnd: json.stringOrNull('quiet_end'),
    timezone: json.string('timezone'),
  );

  final bool pushEnabled;

  /// Codes of the enabled kinds, see [includes] and [withKind]. They stay text because
  /// saving sends the whole object: a kind this version does not know must survive it.
  final Set<String> alertKinds;

  /// `HH:mm`; both are set or both are `null`.
  final String? quietStart;
  final String? quietEnd;

  /// Written back unchanged (docs/17, screen 17).
  final String timezone;

  bool includes(AlertKind kind) => alertKinds.contains(kind.code);

  NotificationPreference withKind(AlertKind kind, {required bool enabled}) =>
      _copy(
        alertKinds: enabled
            ? {...alertKinds, kind.code}
            : alertKinds.difference({kind.code}),
      );

  NotificationPreference withPush(bool enabled) => _copy(pushEnabled: enabled);

  /// Pass `null` for both to switch quiet hours off.
  NotificationPreference withQuietHours(String? start, String? end) =>
      NotificationPreference(
        pushEnabled: pushEnabled,
        alertKinds: alertKinds,
        quietStart: start,
        quietEnd: end,
        timezone: timezone,
      );

  NotificationPreference _copy({bool? pushEnabled, Set<String>? alertKinds}) =>
      NotificationPreference(
        pushEnabled: pushEnabled ?? this.pushEnabled,
        alertKinds: alertKinds ?? this.alertKinds,
        quietStart: quietStart,
        quietEnd: quietEnd,
        timezone: timezone,
      );

  Map<String, Object?> toJson() => {
    'push_enabled': pushEnabled,
    'alert_kinds': alertKinds.toList(),
    'quiet_start': quietStart,
    'quiet_end': quietEnd,
    'timezone': timezone,
  };
}

/// Preferences that replace the general ones on one server.
class ServerNotificationPreference {
  const ServerNotificationPreference({
    required this.serverId,
    required this.serverName,
    required this.preference,
  });

  factory ServerNotificationPreference.fromJson(Json json) =>
      ServerNotificationPreference(
        serverId: json.string('server_id'),
        serverName: json.string('server_name'),
        preference: NotificationPreference.fromJson(json),
      );

  final String serverId;
  final String serverName;
  final NotificationPreference preference;
}

/// Answer to `GET /me/notification-preferences`.
class NotificationPreferences {
  const NotificationPreferences({required this.general, required this.servers});

  factory NotificationPreferences.fromJson(Json json) =>
      NotificationPreferences(
        general: json.object('general', NotificationPreference.fromJson),
        servers: json.list('servers', ServerNotificationPreference.fromJson),
      );

  final NotificationPreference general;
  final List<ServerNotificationPreference> servers;
}
