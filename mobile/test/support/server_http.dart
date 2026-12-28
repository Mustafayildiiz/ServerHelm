import 'package:dio/dio.dart';

import 'api_docs.dart';
import 'fake_http.dart';

/// A `Server` as in docs/11, with other values where given.
Map<String, Object?> serverJson(
  String id, {
  String name = 'Ev Sunucusu',
  String health = 'ok',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Server'),
  'id': id,
  'name': name,
  'health': health,
  'status': switch (health) {
    'ok' || 'warning' => 'online',
    _ => health,
  },
  'agent_paired': health != 'pending',
  ...values,
};

/// An open alert, as in docs/11.
Map<String, Object?> alertJson(
  String id, {
  String title = 'CPU %92',
  String server = 'Ev Sunucusu',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Alert'),
  'id': id,
  'title': title,
  'server_name': server,
  'status': 'open',
  ...values,
};

/// A `Service` as in docs/11 that the user may do everything with.
Map<String, Object?> serviceJson(
  String id, {
  String name = 'minecraft',
  String status = 'running',
  List<String> capabilities = allServiceCapabilities,
  Map<String, Object?>? active,
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Service'),
  'group_name': null,
  'id': id,
  'server_id': 's1',
  'name': name,
  'status': status,
  'capabilities': capabilities,
  'active_command': active,
  ...values,
};

const allServiceCapabilities = [
  'service.start',
  'service.stop',
  'service.restart',
  'logs.read',
];

/// A `Command` of the signed-in user, as in docs/11, without a result unless given.
Map<String, Object?> commandJson(
  String id, {
  String action = 'stop',
  String status = 'queued',
  String? message,
  String? output,
  String by = 'user-1',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Command'),
  'id': id,
  'server_id': 's1',
  'service_id': 'v1',
  'action': action,
  'status': status,
  'requested_by': {'id': by, 'display_name': 'Derya Aksoy'},
  'result': const ['succeeded', 'failed', 'rejected'].contains(status)
      ? {'success': status == 'succeeded', 'message': message, 'output': output}
      : null,
  ...values,
};

/// `Service.active_command` for [command].
Map<String, Object?> activeJson(Map<String, Object?> command) => {
  for (final key in ['id', 'action', 'status']) key: command[key],
};

/// A `Member` as in docs/11 that the user may change.
Map<String, Object?> memberJson(
  String id, {
  String name = 'Emre Tiryaki',
  String role = 'operator',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Member'),
  'user_id': id,
  'display_name': name,
  'email': '$id@serverhelm.test',
  'role': role,
  'can_edit': true,
  ...values,
};

/// The codes of docs/11, in their order.
const permissionCodes = [
  'service.start',
  'service.stop',
  'service.restart',
  'logs.read',
  'alert.ack',
  'alert.manage',
  'command.history',
  'report.view',
  'audit.read',
  'member.manage',
];

/// One entry per code, from `true` for everything or a list of service ids. Every other
/// code is off.
List<Map<String, Object?>> grantsJson(Map<String, Object> grants) => [
  for (final code in permissionCodes)
    {
      'code': code,
      'scope': switch (grants[code]) {
        null => 'none',
        true => 'all',
        _ => 'services',
      },
      'service_ids': switch (grants[code]) {
        final List<String> ids => ids,
        _ => const <String>[],
      },
    },
];

/// A `MemberPermissions` as in docs/11. Without [grantable] the user is the owner.
Map<String, Object?> permissionsJson(
  Map<String, Object?> member, {
  Map<String, Object> grants = const {},
  Map<String, Object>? grantable,
  Set<String> assignable = const {'admin', 'operator', 'viewer'},
  List<(String id, String name)> services = const [
    ('v2', 'jellyfin'),
    ('v1', 'minecraft'),
  ],
}) => {
  'member': member,
  'grants': grantsJson(grants),
  'grantable': grantsJson(
    grantable ?? {for (final code in permissionCodes) code: true},
  ),
  'presets': [
    for (final (role, codes) in [
      ('admin', permissionCodes),
      ('operator', permissionCodes.sublist(0, 5)),
      ('viewer', const <String>[]),
    ])
      {
        'role': role,
        'assignable': assignable.contains(role),
        'permissions': codes,
      },
  ],
  'services': [
    for (final (id, name) in services) {'id': id, 'name': name},
  ],
};

/// An `Invite` as in docs/11.
Map<String, Object?> inviteJson(
  String id, {
  String role = 'viewer',
  Map<String, Object?> values = const {},
}) => {...documentedExample('Invite'), 'id': id, 'role': role, ...values};

/// An unread notification about the alert `a1`, as in docs/11.
Map<String, Object?> notificationJson(
  String id, {
  String title = 'CPU %92',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Notification'),
  'id': id,
  'alert_id': 'a1',
  'title': title,
  'read_at': null,
  ...values,
};

/// An `AlertRule` as in docs/11.
Map<String, Object?> ruleJson(
  String id, {
  String server = 's1',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('AlertRule'),
  'id': id,
  'server_id': server,
  ...values,
};

/// A `NotificationPreference` as in docs/11, without quiet hours unless given.
Map<String, Object?> preferenceJson({
  bool push = true,
  List<String> kinds = const ['cpu', 'mem', 'disk'],
  String? start,
  String? end,
  String timezone = 'Europe/Berlin',
}) => {
  'push_enabled': push,
  'alert_kinds': kinds,
  'quiet_start': start,
  'quiet_end': end,
  'timezone': timezone,
};

/// The answer of `POST /invites/preview`.
Map<String, Object?> previewJson({
  String server = 'Ev Sunucusu',
  String role = 'operator',
  bool alreadyMember = false,
}) => {
  'server_name': server,
  'role': role,
  'invited_by': {'id': 'user-2', 'display_name': 'Levent Yıldız'},
  'expires_at': '2030-01-31T14:32:00Z',
  'already_member': alreadyMember,
};

/// A `Metrics` answer with the given points, see [pointJson].
Map<String, Object?> metricsJson(
  List<Map<String, Object?>> points, {
  int bucketSeconds = 300,
}) => {'range': '24h', 'bucket_seconds': bucketSeconds, 'points': points};

Map<String, Object?> pointJson(
  DateTime time, {
  num cpu = 30,
  num mem = 60,
  num disk = 72,
  num? temperature = 54,
  num? cpuMax,
}) => {
  'ts': time.toUtc().toIso8601String(),
  'cpu_avg': cpu,
  'cpu_max': cpuMax ?? cpu,
  'mem_avg': mem,
  'mem_max': mem,
  'disk_max': disk,
  'temp_max': temperature,
};

/// A `Report` as in docs/11 with one entry in [daily] per day; the last one is [to].
Map<String, Object?> reportJson(
  List<int> daily, {
  DateTime? to,
  Map<String, Object?> values = const {},
}) {
  final end = to ?? DateTime.utc(2026, 12, 25, 12);
  return {
    ...documentedExample('Report'),
    'days': daily.length,
    'daily_commands': [
      for (final (index, count) in daily.indexed)
        {
          'date': DateTime.utc(
            end.year,
            end.month,
            end.day - (daily.length - 1 - index),
          ).toIso8601String().substring(0, 10),
          'count': count,
        },
    ],
    ...values,
  };
}

/// An `AuditLog` as in docs/11. Without an [actor] the system did it.
Map<String, Object?> auditJson(
  String id, {
  String action = 'command.denied',
  String result = 'denied',
  String? actor = 'Emre',
  Map<String, Object?> metadata = const {
    'service_name': 'jellyfin',
    'action': 'stop',
  },
  DateTime? time,
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('AuditLog'),
  'id': id,
  'actor': actor == null ? null : {'id': 'user-$actor', 'display_name': actor},
  'action': action,
  'result': result,
  'metadata': metadata,
  if (time != null) 'created_at': time.toUtc().toIso8601String(),
  ...values,
};

/// Answers the requests of screens 3 to 17 and 24 from a few lists, through the real
/// network layer. [on] replaces the answer to one call.
class ServerHttp extends FakeHttp {
  ServerHttp({
    this.servers = const [],
    this.alerts = const [],
    this.services = const [],
    this.commands = const [],
    this.members = const [],
    this.permissions,
    this.invites = const [],
  }) : super((_) => throw StateError('replaced below')) {
    answer = _answer;
  }

  List<Map<String, Object?>> servers;
  List<Map<String, Object?>> alerts;
  List<Map<String, Object?>> services;

  /// History of every service, newest first. A new command does not appear by itself.
  List<Map<String, Object?>> commands;
  List<Map<String, Object?>> members;

  /// Permissions of every member.
  Map<String, Object?>? permissions;
  List<Map<String, Object?>> invites;
  Map<String, Object?> metrics = documentedExample('Metrics');
  int unread = 0;

  /// The same for every period.
  Map<String, Object?> report = documentedExample('Report');

  /// Newest first. Only the result filters them.
  List<Map<String, Object?>> auditLogs = [];

  /// Per call, for example `GET /servers`.
  final Map<String, Answer> on = {};

  /// Newest first.
  List<Map<String, Object?>> notifications = [];

  /// Rules of every server.
  List<Map<String, Object?>> rules = [];
  Map<String, Object?> preferences = {
    'general': preferenceJson(),
    'servers': <Object?>[],
  };

  /// Items on one page of alerts, notifications and audit logs.
  int pageSize = 50;

  int count(String call) => calls.where((made) => made == call).length;

  /// Search texts of the list requests, in order. No text is `null`.
  List<String?> get searches => [
    for (final request in requests)
      if (request.call == 'GET /servers') request.uri.queryParameters['q'],
  ];

  /// Bodies of the requests to [call], in order.
  List<Map<String, Object?>> bodies(String call) => [
    for (final request in requests)
      if (request.call == call) request.body! as Map<String, Object?>,
  ];

  ResponseBody listAnswer(RequestOptions request) => _found(servers, request);

  ResponseBody servicesAnswer(RequestOptions request) =>
      _found(services, request);

  /// Those of [rows] with the search text in their name.
  ResponseBody _found(List<Map<String, Object?>> rows, RequestOptions request) {
    final text = request.uri.queryParameters['q'] ?? '';
    return jsonAnswer(200, {
      'items': [
        for (final row in rows)
          if ('${row['name']}'.toLowerCase().contains(text.toLowerCase())) row,
      ],
    });
  }

  Future<ResponseBody> _answer(RequestOptions request) async {
    final call = '${request.method} ${request.path}';
    if (on[call] case final answer?) return answer(request);
    return switch (call) {
      'GET /servers' => listAnswer(request),
      'GET /alerts' => jsonAnswer(200, _page(_alertsFor(request), request)),
      'GET /notifications' => jsonAnswer(200, {
        ..._page(notifications, request),
        'unread_count': unread,
      }),
      'GET /me/notification-preferences' => jsonAnswer(200, preferences),
      'POST /devices' => jsonAnswer(204, null),
      _ when request.method != 'GET' => _one(request),
      _ when call.endsWith('/metrics') => jsonAnswer(200, metrics),
      _ when call.endsWith('/reports') => jsonAnswer(200, report),
      _ when call.endsWith('/audit-logs') => jsonAnswer(
        200,
        _page(_auditLogsFor(request), request),
      ),
      _ when call.endsWith('/alert-rules') => jsonAnswer(200, {'items': rules}),
      _ when call.endsWith('/members') => jsonAnswer(200, {'items': members}),
      _ when call.endsWith('/permissions') =>
        permissions == null
            ? errorAnswer(404, 'not_found')
            : jsonAnswer(200, permissions),
      _ when call.endsWith('/invites') => jsonAnswer(200, {'items': invites}),
      _ when call.endsWith('/services') => servicesAnswer(request),
      _ when call.endsWith('/commands') => jsonAnswer(200, {
        'items': commands,
        'next_cursor': null,
      }),
      _ => _one(request),
    };
  }

  List<Map<String, Object?>> _alertsFor(RequestOptions request) {
    final statuses = request.uri.queryParameters['status']?.split(',');
    return [
      for (final alert in alerts)
        if (statuses == null || statuses.contains(alert['status'])) alert,
    ];
  }

  List<Map<String, Object?>> _auditLogsFor(RequestOptions request) {
    final result = request.uri.queryParameters['result'];
    return [
      for (final log in auditLogs)
        if (result == null || log['result'] == result) log,
    ];
  }

  /// The cursor is the place of the next item.
  Map<String, Object?> _page(
    List<Map<String, Object?>> rows,
    RequestOptions request,
  ) {
    final query = request.uri.queryParameters;
    final start = int.parse(query['cursor'] ?? '0');
    final end = start + int.parse(query['limit'] ?? '$pageSize');
    return {
      'items': rows.skip(start).take(end - start).toList(),
      'next_cursor': end < rows.length ? '$end' : null,
    };
  }

  ResponseBody _one(RequestOptions request) {
    if (request.method == 'GET') {
      for (final (path, rows) in [
        ('/servers', servers),
        ('/services', services),
        ('/commands', commands),
        ('/alerts', alerts),
      ]) {
        for (final row in rows) {
          if (request.path == '$path/${row['id']}') return jsonAnswer(200, row);
        }
      }
    }
    return errorAnswer(404, 'not_found');
  }
}
