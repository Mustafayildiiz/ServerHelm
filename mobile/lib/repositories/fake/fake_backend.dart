import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../../models/json.dart';
import '../../models/models.dart';
import '../../services/api_exception.dart';
import '../../services/session.dart';
import 'fake_terminal.dart';

/// An API object as JSON, exactly as docs/11 describes it.
typedef Row = Map<String, Object?>;

/// Who may call an endpoint.
enum FakeAccess { public, signedIn, verified }

/// The data behind the fake repositories (`USE_FAKE_API=true`).
///
/// It starts with the files in `assets/fake/`, keeps changes until the app closes, and
/// follows the rules of docs/06 and docs/11 closely enough to build and test every
/// screen without a backend. Any password of 10 or more characters signs a sample user
/// in.
class FakeBackend {
  FakeBackend._(
    Map<String, Row> files, {
    required this._session,
    required this._now,
    required this.latency,
  }) : errors = files['errors']!,
       metrics = files['metrics']!,
       report = files['report']!,
       memberPermissions = MemberPermissions.fromJson(
         Json(files['member_permissions']),
       ),
       defaultPreference =
           files['notification_preferences']!['general']! as Row,
       users = _items(files, 'users'),
       servers = _items(files, 'servers'),
       services = _items(files, 'services'),
       commands = _items(files, 'commands'),
       alertRules = _items(files, 'alert_rules'),
       alerts = _items(files, 'alerts'),
       auditLogs = _items(files, 'audit_logs') {
    final firstServer = auditedServerId;
    for (final user in users) {
      final id = user['id']! as String;
      notifications[id] = _items(files, 'notifications');
      preferences[id] = _copy(files['notification_preferences']!);
    }
    // The operator with permissions of their own.
    final customized = memberPermissions.member.userId;
    for (final server in servers) {
      final id = server['id']! as String;
      members[id] = _items(files, 'members');
      grants[(id, customized)] = memberPermissions.grants;
    }
    final [several, single, ...] = _items(files, 'invites');
    invites.addAll([
      FakeInvite(firstServer, inviteCode, several),
      FakeInvite(firstServer, 'BBBB-BBBB-BBBB', single),
      FakeInvite(firstServer, expiredInviteCode, {
        ...single,
        'id': newId(),
        'expires_at': single['created_at'],
      }),
      FakeInvite(firstServer, revokedInviteCode, {...single, 'id': newId()})
        ..revoked = true,
      FakeInvite(firstServer, usedInviteCode, {
        ...single,
        'id': newId(),
        'used_count': 1,
      }),
    ]);
  }

  /// Reads the files in `assets/fake/`. Tests replace the clock with [now] and set
  /// [latency] to zero.
  static Future<FakeBackend> load(
    AssetBundle assets, {
    required SessionManager session,
    DateTime Function() now = DateTime.now,
    Duration latency = const Duration(milliseconds: 400),
  }) async {
    final files = <String, Row>{};
    for (final name in _files) {
      final text = await assets.loadString('assets/fake/$name.json');
      files[name] = jsonDecode(_shiftTimes(text, now())) as Row;
    }
    return FakeBackend._(files, session: session, now: now, latency: latency);
  }

  static const _files = [
    'alert_rules',
    'alerts',
    'audit_logs',
    'commands',
    'errors',
    'invites',
    'member_permissions',
    'members',
    'metrics',
    'notification_preferences',
    'notifications',
    'report',
    'servers',
    'services',
    'users',
  ];

  /// The moment the sample files describe.
  static final _sampleTime = DateTime.utc(2026, 1, 31, 14, 32);

  static const verificationCode = '123456';
  static const pairingCode = 'K7F2-9QXM';

  /// Invites the user as an operator; the other codes show the error states.
  static const inviteCode = 'AAAA-BBBB-CCCC';
  static const expiredInviteCode = 'DDDD-DDDD-DDDD';
  static const revokedInviteCode = 'EEEE-EEEE-EEEE';
  static const usedInviteCode = 'FFFF-FFFF-FFFF';

  /// Reset token that is refused. Every other one works once.
  static const expiredResetToken = 'expired';

  final SessionManager _session;
  final DateTime Function() _now;

  /// How long an answer takes.
  final Duration latency;

  final Row errors;
  final Row metrics;
  final Row report;

  /// Permissions of the sample operator on the first server, and the presets.
  final MemberPermissions memberPermissions;
  final Row defaultPreference;
  final List<Row> users;
  final List<Row> servers;
  final List<Row> services;
  final List<Row> commands;
  final List<Row> alertRules;
  final List<Row> alerts;
  final List<Row> auditLogs;
  final List<FakeInvite> invites = [];

  /// Server the sample audit log is about.
  late final auditedServerId = servers.first['id']! as String;

  /// Per server.
  final Map<String, List<Row>> members = {};

  /// Permissions of the members who do not simply have those of their role. A code that is
  /// missing is switched off.
  final Map<(String serverId, String userId), List<PermissionGrant>> grants =
      {};

  /// Who may open the terminal besides the owner.
  final Set<(String serverId, String userId)> terminalMembers = {};

  /// Every terminal that was opened, newest last.
  final List<FakeTerminalConnection> terminals = [];

  /// Per user.
  final Map<String, List<Row>> notifications = {};
  final Map<String, Row> preferences = {};

  /// User that each device token belongs to.
  final Map<String, String> devices = {};

  /// Reset tokens that were used.
  final Set<String> usedResetTokens = {};

  /// Last verification code sent to a user.
  final Map<String, FakeCode> codes = {};

  /// Command for each idempotency key of a user, with the request that used it first.
  final Map<(String userId, String key), ({String request, Row command})>
  idempotencyKeys = {};

  final Map<String, CommandResultPlan> _plans = {};
  final Map<String, DateTime> _pairedAt = {};
  final List<ApiException> _failures = [];
  CommandResultPlan _nextPlan = const CommandResultPlan.succeed();
  String? _userId;
  int _lastId = 0;

  // Hooks for tests.

  /// Makes the next call fail, for example with [error].
  void failNext(ApiException error) => _failures.add(error);

  /// Whether a call is still waiting for its answer.
  bool get isBusy => _running > 0;
  int _running = 0;

  /// Decides how the next command ends. Later ones succeed again.
  void planNextCommand(CommandResultPlan plan) => _nextPlan = plan;

  // Calls.

  /// Runs [action] as one request of the signed-in user.
  Future<T> call<T>(
    T Function() action, {
    FakeAccess access = FakeAccess.verified,
  }) async {
    final session = _session.state.value;
    if (latency > Duration.zero) {
      _running++;
      await Future<void>.delayed(latency);
      _running--;
    }
    try {
      if (_failures.isNotEmpty) throw _failures.removeAt(0);
      if (access != FakeAccess.public) {
        if (session is! SignedIn) throw error(ApiErrorCode.unauthorized);
        _userId = session.user.id;
        if (access == FakeAccess.verified && user['email_verified'] != true) {
          throw error(ApiErrorCode.emailNotVerified);
        }
      }
      _advance();
      return action();
    } on ApiException catch (error) {
      if (access != FakeAccess.public && session is SignedIn) {
        _session.handleError(session.id, error.code);
      }
      rethrow;
    }
  }

  /// The error of the backend for [code], with the text of docs/18
  /// unless the endpoint has its own [message].
  ApiException error(
    ApiErrorCode code, {
    String? message,
    Map<String, String> fields = const {},
    Duration? retryAfter,
  }) {
    final entry = Json(errors[code.code]);
    return ApiException(
      code,
      message ?? entry.string('message'),
      statusCode: entry.integer('status'),
      fields: fields,
      retryAfter: retryAfter,
      requestId: 'fake',
    );
  }

  DateTime now() => _now().toUtc();

  String newId() =>
      'f0000000-0000-0000-0000-${'${++_lastId}'.padLeft(12, '0')}';

  /// A code from the alphabet of the backend.
  String newInviteCode() {
    const alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
    final id = ++_lastId;
    return 'TEST-TEST-TE${alphabet[id ~/ alphabet.length % alphabet.length]}'
        '${alphabet[id % alphabet.length]}';
  }

  /// The signed-in user, inside [call].
  Row get user => users.firstWhere((user) => user['id'] == _userId);
  String get userId => _userId!;
  Row get userRef => {'id': user['id'], 'display_name': user['display_name']};

  /// Entry with [id], or a `not_found` error.
  Row find(List<Row> rows, String id) => rows.firstWhere(
    (row) => row['id'] == id,
    orElse: () => throw error(ApiErrorCode.notFound),
  );

  /// Cuts one page out of [rows]. The cursor is the index of its first row.
  Row page(List<Row> rows, String? cursor, int? limit) {
    final start = cursor == null ? 0 : int.parse(cursor);
    final end = start + (limit ?? 50);
    return {
      'items': rows.skip(start).take(end - start).toList(),
      'next_cursor': end < rows.length ? '$end' : null,
    };
  }

  // Permissions (docs/06). They stand in for the backend's decision; the app itself
  // reads only `capabilities`.

  static const _everyMember = ['server.view', 'service.view'];

  /// V2, which the backend already sends.
  static const _onlyOwner = ['server.manage', 'backup.run', 'ai.summary'];
  static const _ofService = [
    'service.start',
    'service.stop',
    'service.restart',
    'logs.read',
  ];

  Row? memberOf(String serverId, String userId) => members[serverId]
      ?.where((member) => member['user_id'] == userId)
      .firstOrNull;

  String roleIn(String serverId) =>
      memberOf(serverId, userId)?['role'] as String? ??
      (throw error(ApiErrorCode.notFound));

  bool isMember(String serverId) => memberOf(serverId, userId) != null;

  /// What [member] may do, one entry per code that can be given.
  List<PermissionGrant> grantsOf(String serverId, Row member) {
    final role = member['role'];
    final stored = grants[(serverId, member['user_id']! as String)];
    return [
      for (final code in memberPermissions.grants.map((grant) => grant.code))
        if (role == Role.owner.code)
          PermissionGrant.all(code)
        else if (stored != null)
          stored.firstWhere(
            (grant) => grant.code == code,
            orElse: () => PermissionGrant.none(code),
          )
        else
          presetOf(role! as String).grantOf(code),
    ];
  }

  PermissionPreset presetOf(String role) => memberPermissions.presets
      .firstWhere((preset) => preset.role.code == role);

  bool isCustomized(String serverId, Row member) =>
      member['role'] != Role.owner.code &&
      grantsOf(serverId, member).any(
        (grant) =>
            grant != presetOf(member['role']! as String).grantOf(grant.code),
      );

  List<String> capabilitiesIn(String serverId) {
    final role = roleIn(serverId);
    return [
      ..._everyMember,
      for (final grant in grantsOf(serverId, memberOf(serverId, userId)!))
        if (grant.isAll) grant.code,
      if (role == Role.owner.code) ..._onlyOwner,
      if (mayOpenTerminal(serverId, userId)) Capability.terminalOpen.code,
    ];
  }

  bool mayOpenTerminal(String serverId, String userId) =>
      memberOf(serverId, userId)?['role'] == Role.owner.code ||
      terminalMembers.contains((serverId, userId));

  /// The most that the signed-in user may give to somebody.
  List<PermissionGrant> grantableIn(String serverId) {
    final isOwner = roleIn(serverId) == Role.owner.code;
    final own = grantsOf(serverId, memberOf(serverId, userId)!);
    final manages = own.any(
      (grant) => grant.code == Capability.memberManage.code && grant.isAll,
    );
    return [
      for (final grant in own)
        if (isOwner || manages && grant.code != Capability.memberManage.code)
          grant
        else
          PermissionGrant.none(grant.code),
    ];
  }

  static bool isWithin(
    List<PermissionGrant> grants,
    List<PermissionGrant> grantable,
  ) => grants.every(
    (grant) =>
        grant.isOff ||
        grantable.any((most) => most.code == grant.code && most.covers(grant)),
  );

  bool mayAssign(String serverId, PermissionPreset preset) =>
      capabilitiesIn(serverId).contains(Capability.memberManage.code) &&
      isWithin([
        for (final code in preset.permissions) PermissionGrant.all(code),
      ], grantableIn(serverId));

  List<String> assignableRoles(String serverId) => [
    for (final preset in memberPermissions.presets)
      if (mayAssign(serverId, preset)) preset.role.code,
  ];

  bool canEdit(String serverId, Row member) =>
      member['user_id'] != userId &&
      member['role'] != Role.owner.code &&
      capabilitiesIn(serverId).contains(Capability.memberManage.code) &&
      isWithin(grantsOf(serverId, member), grantableIn(serverId));

  List<String> serviceCapabilities(Row service) {
    final serverId = service['server_id']! as String;
    roleIn(serverId);
    return [
      for (final grant in grantsOf(serverId, memberOf(serverId, userId)!))
        if (_ofService.contains(grant.code) &&
            grant.allows(service['id']! as String))
          grant.code,
    ];
  }

  /// Throws `not_found` for strangers and `forbidden` for members without [code].
  void require(String serverId, String code) {
    if (!capabilitiesIn(serverId).contains(code)) {
      throw error(ApiErrorCode.forbidden);
    }
  }

  void requireForService(Row service, String code) {
    if (!serviceCapabilities(service).contains(code)) {
      throw error(ApiErrorCode.forbidden);
    }
  }

  // Objects as the signed-in user sees them.

  Row serverView(Row server) {
    final id = server['id']! as String;
    final openAlerts = alerts
        .where(
          (alert) =>
              alert['server_id'] == id &&
              alert['status'] != AlertStatus.resolved.code,
        )
        .length;
    final online = server['status'] == ServerStatus.online.code;
    final sample = server['latest_metrics'] as Row?;
    return {
      ...server,
      'health': switch (server['status']) {
        'online' => openAlerts > 0 ? 'warning' : 'ok',
        final status => status,
      },
      'agent_paired': isPaired(server),
      if (online) 'last_seen_at': iso(now()),
      if (online && sample != null)
        'latest_metrics': {...sample, 'ts': iso(now())},
      'my_role': roleIn(id),
      'capabilities': capabilitiesIn(id),
      'assignable_roles': assignableRoles(id),
      'terminal': mayOpenTerminal(id, userId)
          ? server['terminal'] ?? TerminalAvailability.disabled.code
          : null,
      'open_alert_count': openAlerts,
      'service_count': services
          .where(
            (service) =>
                service['server_id'] == id &&
                service['status'] != ServiceStatus.missing.code,
          )
          .length,
      'member_count': members[id]!.length,
    };
  }

  Row serviceView(Row service) {
    final active = activeCommand(service);
    return {
      ...service,
      'capabilities': serviceCapabilities(service),
      'active_command': active == null
          ? null
          : {
              for (final key in ['id', 'action', 'status']) key: active[key],
            },
    };
  }

  Row memberView(String serverId, Row member) => {
    ...member,
    'customized': isCustomized(serverId, member),
    'can_edit': canEdit(serverId, member),
  };

  Row commandView(Row command) {
    final result = command['result'] as Row?;
    final service = find(services, command['service_id']! as String);
    if (result == null ||
        serviceCapabilities(service).contains(Capability.logsRead.code)) {
      return command;
    }
    return {
      ...command,
      'result': {...result, 'output': null},
    };
  }

  Row alertView(Row alert) => {
    ...alert,
    'can_ack': capabilitiesIn(alert['server_id']! as String)
        .contains(Capability.alertAck.code),
  };

  // Changes over time.

  /// The unfinished start, stop or restart command of [service].
  Row? activeCommand(Row service) => commands
      .where(
        (command) =>
            command['service_id'] == service['id'] &&
            command['action'] != CommandAction.logsTail.code &&
            !CommandStatus.parse(command['status']! as String).isFinal,
      )
      .firstOrNull;

  Row addCommand(Row service, CommandAction action, Row args) {
    final command = <String, Object?>{
      'id': newId(),
      'server_id': service['server_id'],
      'service_id': service['id'],
      'service_name': service['name'],
      'action': action.code,
      'args': args,
      'status': CommandStatus.queued.code,
      'requested_by': userRef,
      'created_at': iso(now()),
      'sent_at': null,
      'acked_at': null,
      'finished_at': null,
      'expires_at': iso(now().add(const Duration(minutes: 5))),
      'result': null,
    };
    _plans[command['id']! as String] = _nextPlan;
    _nextPlan = const CommandResultPlan.succeed();
    commands.insert(0, command);
    return command;
  }

  /// The agent of [serverId] was paired; it reports for the first time a bit later.
  void agentPaired(String serverId) => _pairedAt[serverId] = now();
  bool isPaired(Row server) =>
      server['status'] != ServerStatus.pending.code ||
      _pairedAt.containsKey(server['id']);

  void agentRevoked(Row server) {
    _pairedAt.remove(server['id']);
    server['status'] = ServerStatus.pending.code;
    for (final command in commands) {
      if (command['server_id'] == server['id'] &&
          !CommandStatus.parse(command['status']! as String).isFinal) {
        _finish(command, CommandStatus.timeout, now(), null);
      }
    }
  }

  /// Brings everything that happens by itself up to the current time. It runs before
  /// every call, so no timer is needed and a test only has to move the clock.
  void _advance() {
    for (final server in servers) {
      final paired = _pairedAt[server['id']];
      if (server['status'] != ServerStatus.pending.code || paired == null) {
        continue;
      }
      final firstReport = paired.add(const Duration(seconds: 5));
      if (now().isBefore(firstReport)) continue;
      server.addAll({
        'status': ServerStatus.online.code,
        'last_seen_at': iso(firstReport),
        'booted_at': iso(firstReport.subtract(const Duration(hours: 1))),
        'os_info': 'Ubuntu 24.04',
        'agent_version': '0.1.0',
      });
    }
    commands.forEach(_advanceCommand);
  }

  /// `queued` → `sent` after 1 s → `acked` after 2 s → finished after 5 s. Without a
  /// connected agent it stays `queued` until it expires.
  void _advanceCommand(Row command) {
    if (CommandStatus.parse(command['status']! as String).isFinal) return;
    final server = find(servers, command['server_id']! as String);
    final created = DateTime.parse(command['created_at']! as String);
    final expires = DateTime.parse(command['expires_at']! as String);
    if (server['status'] != ServerStatus.online.code) {
      if (!now().isBefore(expires)) {
        _finish(command, CommandStatus.timeout, expires, null);
      }
      return;
    }

    final age = now().difference(created);
    void reach(int seconds, String status, String key) {
      if (age < Duration(seconds: seconds)) return;
      command['status'] = status;
      command[key] ??= iso(created.add(Duration(seconds: seconds)));
    }

    final plan = _plans[command['id']] ?? const CommandResultPlan.succeed();
    reach(1, CommandStatus.sent.code, 'sent_at');
    if (plan.status == CommandStatus.rejected) {
      if (age < const Duration(seconds: 2)) return;
    } else {
      reach(2, CommandStatus.acked.code, 'acked_at');
      if (age < const Duration(seconds: 5)) return;
    }
    final succeeded = plan.status == CommandStatus.succeeded;
    final action = CommandAction.parse(command['action']! as String);
    _finish(command, plan.status, created.add(const Duration(seconds: 5)), {
      'success': succeeded,
      'message': plan.message,
      'output': succeeded && action == CommandAction.logsTail
          ? _logs(command)
          : null,
    });
    if (!succeeded || action == CommandAction.logsTail) return;
    find(
      services,
      command['service_id']! as String,
    )['status'] = action == CommandAction.stop
        ? ServiceStatus.stopped.code
        : ServiceStatus.running.code;
  }

  void _finish(Row command, CommandStatus status, DateTime at, Row? result) {
    command['status'] = status.code;
    command['finished_at'] = iso(at);
    command['result'] = result;
  }

  String _logs(Row command) {
    final created = DateTime.parse(command['created_at']! as String);
    final lines = (command['args']! as Row)['lines']! as int;
    return [
      for (var i = lines; i > 0; i--)
        '${iso(created.subtract(Duration(seconds: 7 * i)))} '
            '${command['service_name']}: sample line ${lines - i + 1}\n',
    ].join();
  }

  static String iso(DateTime time) => time.toUtc().toIso8601String();

  static List<Row> _items(Map<String, Row> files, String name) => [
    for (final item in files[name]!['items']! as List<Object?>)
      _copy(item! as Row),
  ];

  static Row _copy(Row row) => jsonDecode(jsonEncode(row)) as Row;

  /// Moves all times and days of a sample file so that they fit to [now].
  static String _shiftTimes(String text, DateTime now) {
    final utc = now.toUtc();
    final offset = utc.difference(_sampleTime);
    final days = DateTime.utc(
      utc.year,
      utc.month,
      utc.day,
    ).difference(DateTime.utc(2026, 1, 31)).inDays;
    return text
        .replaceAllMapped(
          RegExp(r'"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)"'),
          (match) => '"${iso(DateTime.parse(match[1]!).add(offset))}"',
        )
        .replaceAllMapped(RegExp(r'"(\d{4}-\d\d-\d\d)"'), (match) {
          final day = DateTime.parse('${match[1]}T00:00:00Z');
          return '"${iso(day.add(Duration(days: days))).substring(0, 10)}"';
        });
  }
}

/// How a fake command ends.
class CommandResultPlan {
  const CommandResultPlan.succeed()
    : status = CommandStatus.succeeded,
      message = null;

  /// The agent tried it, and Docker refused with [message].
  const CommandResultPlan.fail(this.message) : status = CommandStatus.failed;

  /// The agent did not try it because of [message].
  const CommandResultPlan.reject(this.message)
    : status = CommandStatus.rejected;

  final CommandStatus status;
  final String? message;
}

/// A verification code: valid for 15 minutes and 5 wrong attempts.
class FakeCode {
  FakeCode(this.sentAt);

  final DateTime sentAt;
  int attempts = 0;

  bool isUsable(DateTime now) =>
      attempts < 5 && now.difference(sentAt) < const Duration(minutes: 15);
}

/// Codes are accepted without dashes and in lower case.
String normalizeFakeCode(String code) =>
    code.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

/// An invite with what the API does not show.
class FakeInvite {
  FakeInvite(this.serverId, this.code, this.row);

  final String serverId;
  final String code;
  final Row row;
  bool revoked = false;

  bool get isExhausted =>
      row['used_count']! as int >= (row['max_uses']! as int);

  bool isExpired(DateTime now) =>
      !now.isBefore(DateTime.parse(row['expires_at']! as String));

  bool isUsable(DateTime now) => !revoked && !isExpired(now) && !isExhausted;
}
