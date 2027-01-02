import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/repositories/repositories.dart';
import 'package:serverhelm/services/api_client.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';

import '../support/api_docs.dart';
import '../support/fake_http.dart';

/// Endpoints of the user API in docs/11, with `{}` for every id. Those marked "(eski)" are
/// for older versions of the app.
Set<String> _documentedEndpoints() {
  final text = File('../docs/11-api-sozlesmesi.md').readAsStringSync();
  final userApi = text.substring(
    text.indexOf('## Kimlik uçları'),
    text.indexOf('## Genel (kimliksiz) yollar'),
  );
  return {
    for (final row in RegExp(
      r'^\| `([A-Z]+ /[^`]*)`(?! \(eski\))',
      multiLine: true,
    ).allMatches(userApi))
      row[1]!.replaceAll(RegExp(r'\{\w+\}'), '{}'),
  };
}

Object _list(String object) => {
  'items': [documentedExample(object)],
};

Object _page(String object) => {
  'items': [documentedExample(object)],
  'next_cursor': 'next',
};

typedef _Call = ({
  String endpoint,
  Future<Object?> Function(Repositories api) call,
  Object? answer,
  Object? body,
  Map<String, String> query,
});

_Call _call(
  String endpoint,
  Future<Object?> Function(Repositories api) call, {
  Object? answer,
  Object? body,
  Map<String, String> query = const {},
}) =>
    (endpoint: endpoint, call: call, answer: answer, body: body, query: query);

final _preference = NotificationPreference.fromJson(
  Json(documentedExample('NotificationPreference')),
);

final _calls = <_Call>[
  _call(
    'POST /servers/{}/terminal',
    (api) => api.terminals.open('ID', password: 'test-password'),
    answer: {'session_id': '2', 'expires_at': '2030-01-31T14:32:00Z'},
    body: {'password': 'test-password'},
  ),
  _call(
    'POST /auth/register',
    (api) => api.auth.register(
      displayName: 'Derya',
      email: 'a@serverhelm.test',
      password: 'test-password',
    ),
    answer: authJson('1'),
    body: {
      'display_name': 'Derya',
      'email': 'a@serverhelm.test',
      'password': 'test-password',
    },
  ),
  _call(
    'POST /auth/login',
    (api) =>
        api.auth.login(email: 'a@serverhelm.test', password: 'test-password'),
    answer: authJson('1'),
    body: {'email': 'a@serverhelm.test', 'password': 'test-password'},
  ),
  _call(
    'POST /auth/logout',
    (api) => api.auth.logout(refreshToken: 'test-refresh-1'),
    body: {'refresh_token': 'test-refresh-1'},
  ),
  _call(
    'POST /auth/logout',
    (api) =>
        api.auth.logout(refreshToken: 'test-refresh-1', fcmToken: 'test-fcm'),
    body: {'refresh_token': 'test-refresh-1', 'fcm_token': 'test-fcm'},
  ),
  _call(
    'POST /auth/forgot-password',
    (api) => api.auth.forgotPassword('a@serverhelm.test'),
    body: {'email': 'a@serverhelm.test'},
  ),
  _call(
    'POST /auth/reset-password',
    (api) => api.auth.resetPassword(
      token: 'test-reset-token',
      password: 'test-password',
    ),
    body: {'token': 'test-reset-token', 'password': 'test-password'},
  ),
  _call(
    'POST /auth/verify-email',
    (api) => api.account.verifyEmail('123456'),
    answer: userJson(),
    body: {'code': '123456'},
  ),
  _call(
    'POST /auth/resend-verification',
    (api) => api.account.resendVerification(),
  ),
  _call('GET /me', (api) => api.account.me(), answer: userJson()),
  _call(
    'PATCH /me',
    (api) => api.account.updateDisplayName('Derya'),
    answer: userJson(),
    body: {'display_name': 'Derya'},
  ),
  _call(
    'PATCH /me/email',
    (api) => api.account.changeEmail('b@serverhelm.test'),
    answer: userJson(),
    body: {'email': 'b@serverhelm.test'},
  ),
  _call(
    'POST /me/password',
    (api) => api.account.changePassword(
      currentPassword: 'test-password',
      newPassword: 'test-password-2',
    ),
    body: {
      'current_password': 'test-password',
      'new_password': 'test-password-2',
    },
  ),
  _call(
    'POST /me/delete',
    (api) => api.account.delete('test-password'),
    body: {'password': 'test-password'},
  ),
  _call(
    'GET /me/notification-preferences',
    (api) => api.notifications.preferences(),
    answer: {
      'general': documentedExample('NotificationPreference'),
      'servers': <Object?>[],
    },
  ),
  _call(
    'PUT /me/notification-preferences',
    (api) => api.notifications.updateGeneralPreference(_preference),
    answer: documentedExample('NotificationPreference'),
    body: documentedExample('NotificationPreference'),
  ),
  _call(
    'PUT /me/notification-preferences/servers/{}',
    (api) => api.notifications.updateServerPreference('ID', _preference),
    answer: documentedExample('NotificationPreference'),
    body: documentedExample('NotificationPreference'),
  ),
  _call(
    'DELETE /me/notification-preferences/servers/{}',
    (api) => api.notifications.deleteServerPreference('ID'),
  ),
  _call(
    'POST /devices',
    (api) => api.notifications.registerDevice('test-fcm'),
    body: {'fcm_token': 'test-fcm', 'platform': 'android'},
  ),
  _call(
    'GET /servers',
    (api) => api.servers.servers(query: 'ev', health: ServerHealth.warning),
    answer: _list('Server'),
    query: {'q': 'ev', 'health': 'warning'},
  ),
  _call(
    'POST /servers',
    (api) => api.servers.create(name: 'Ev'),
    answer: documentedExample('Server'),
    body: {'name': 'Ev'},
  ),
  _call(
    'GET /servers/{}',
    (api) => api.servers.server('ID'),
    answer: documentedExample('Server'),
  ),
  _call(
    'PATCH /servers/{}',
    (api) => api.servers.update('ID', description: ''),
    answer: documentedExample('Server'),
    body: {'description': ''},
  ),
  _call('DELETE /servers/{}', (api) => api.servers.delete('ID')),
  _call(
    'POST /servers/{}/pair',
    (api) => api.servers.pair('ID', 'K7F2-9QXM'),
    answer: documentedExample('Server'),
    body: {'code': 'K7F2-9QXM'},
  ),
  _call(
    'POST /servers/{}/agent/revoke',
    (api) => api.servers.revokeAgent('ID'),
    answer: documentedExample('Server'),
  ),
  _call(
    'GET /servers/{}/metrics',
    (api) => api.servers.metrics('ID', MetricsRange.week),
    answer: documentedExample('Metrics'),
    query: {'range': '7d'},
  ),
  _call(
    'GET /servers/{}/reports',
    (api) => api.servers.report('ID', days: 30),
    answer: documentedExample('Report'),
    query: {'days': '30'},
  ),
  _call(
    'GET /servers/{}/services',
    (api) => api.services.services(
      'ID',
      query: 'mine',
      status: ServiceStatus.running,
      kind: ServiceKind.gameServer,
    ),
    answer: _list('Service'),
    query: {'q': 'mine', 'status': 'running', 'kind': 'game_server'},
  ),
  _call(
    'GET /services/{}',
    (api) => api.services.service('ID'),
    answer: documentedExample('Service'),
  ),
  _call(
    'POST /services/{}/commands',
    (api) => api.services.run(
      'ID',
      CommandAction.restart,
      idempotencyKey: 'test-key-1',
    ),
    answer: documentedExample('Command'),
    body: {'action': 'restart', 'idempotency_key': 'test-key-1'},
  ),
  _call(
    'POST /services/{}/logs',
    (api) =>
        api.services.requestLogs('ID', lines: 50, idempotencyKey: 'test-key-2'),
    answer: documentedExample('Command'),
    body: {'lines': 50, 'idempotency_key': 'test-key-2'},
  ),
  _call(
    'GET /commands/{}',
    (api) => api.services.command('ID'),
    answer: documentedExample('Command'),
  ),
  _call(
    'GET /servers/{}/commands',
    (api) => api.services.commands(
      'ID',
      serviceId: 'S',
      statuses: {CommandStatus.queued, CommandStatus.sent},
      from: DateTime.utc(2026),
      to: DateTime.utc(2027),
      cursor: 'c',
      limit: 20,
    ),
    answer: _page('Command'),
    query: {
      'service_id': 'S',
      'status': 'queued,sent',
      'from': '2026-01-01T00:00:00.000Z',
      'to': '2027-01-01T00:00:00.000Z',
      'cursor': 'c',
      'limit': '20',
    },
  ),
  _call(
    'GET /servers/{}/members',
    (api) => api.members.members('ID'),
    answer: _list('Member'),
  ),
  _call(
    'DELETE /servers/{}/members/{}',
    (api) => api.members.remove('ID', 'ID'),
  ),
  _call(
    'GET /servers/{}/members/{}/permissions',
    (api) => api.members.permissions('ID', 'ID'),
    answer: documentedExample('MemberPermissions'),
  ),
  _call(
    'PUT /servers/{}/members/{}/permissions',
    (api) => api.members.updatePermissions(
      'ID',
      'ID',
      role: Role.operator,
      grants: [
        PermissionGrant.fromJson(Json(documentedExample('PermissionGrant'))),
      ],
    ),
    answer: documentedExample('MemberPermissions'),
    body: {
      'role': 'operator',
      'grants': [documentedExample('PermissionGrant')],
    },
  ),
  _call(
    'GET /servers/{}/invites',
    (api) => api.invites.invites('ID'),
    answer: _list('Invite'),
  ),
  _call(
    'POST /servers/{}/invites',
    (api) => api.invites.create(
      'ID',
      role: Role.operator,
      expiresInDays: 7,
      maxUses: 3,
    ),
    answer: {
      ...documentedExample('Invite'),
      'code': 'AAAA-BBBB-CCCC',
      'url': 'https://serverhelm.invalid/davet/AAAA-BBBB-CCCC',
    },
    body: {'role': 'operator', 'expires_in_days': 7, 'max_uses': 3},
  ),
  _call(
    'DELETE /servers/{}/invites/{}',
    (api) => api.invites.revoke('ID', 'ID'),
  ),
  _call(
    'POST /invites/preview',
    (api) => api.invites.preview('AAAA-BBBB-CCCC'),
    answer: {
      'server_name': 'Ev Sunucusu',
      'role': 'operator',
      'invited_by': {'id': 'user-1', 'display_name': 'Derya Aksoy'},
      'expires_at': '2026-01-31T14:32:00Z',
      'already_member': false,
    },
    body: {'code': 'AAAA-BBBB-CCCC'},
  ),
  _call(
    'POST /invites/accept',
    (api) => api.invites.accept('AAAA-BBBB-CCCC'),
    answer: documentedExample('Server'),
    body: {'code': 'AAAA-BBBB-CCCC'},
  ),
  _call(
    'GET /servers/{}/alert-rules',
    (api) => api.alerts.rules('ID'),
    answer: _list('AlertRule'),
  ),
  _call(
    'POST /servers/{}/alert-rules',
    (api) => api.alerts.createRule(
      'ID',
      const NewAlertRule(
        kind: AlertKind.cpu,
        operator: AlertOperator.above,
        threshold: 90,
        durationSeconds: 300,
        severity: AlertSeverity.warning,
      ),
    ),
    answer: documentedExample('AlertRule'),
    body: {
      'service_id': null,
      'metric': 'cpu',
      'operator': 'gt',
      'threshold': 90.0,
      'duration_s': 300,
      'severity': 'warning',
      'enabled': true,
    },
  ),
  _call(
    'PATCH /alert-rules/{}',
    (api) => api.alerts.updateRule('ID', const AlertRuleChanges(enabled: true)),
    answer: documentedExample('AlertRule'),
    body: {'enabled': true},
  ),
  _call('DELETE /alert-rules/{}', (api) => api.alerts.deleteRule('ID')),
  _call(
    'GET /alerts',
    (api) => api.alerts.alerts(
      statuses: {AlertStatus.open, AlertStatus.acknowledged},
      serverId: 'S',
    ),
    answer: _page('Alert'),
    query: {'status': 'open,acknowledged', 'server_id': 'S'},
  ),
  _call(
    'GET /alerts/{}',
    (api) => api.alerts.alert('ID'),
    answer: documentedExample('Alert'),
  ),
  _call(
    'POST /alerts/{}/ack',
    (api) => api.alerts.acknowledge('ID'),
    answer: documentedExample('Alert'),
  ),
  _call(
    'POST /alerts/{}/resolve',
    (api) => api.alerts.resolve('ID'),
    answer: documentedExample('Alert'),
  ),
  _call(
    'GET /notifications',
    (api) => api.notifications.notifications(cursor: 'c'),
    answer: {
      'items': [documentedExample('Notification')],
      'next_cursor': null,
      'unread_count': 1,
    },
    query: {'cursor': 'c'},
  ),
  _call(
    'POST /notifications/{}/read',
    (api) => api.notifications.markRead('ID'),
  ),
  _call(
    'POST /notifications/read-all',
    (api) => api.notifications.markAllRead(),
  ),
  _call(
    'GET /servers/{}/audit-logs',
    (api) => api.audit.logs(
      'ID',
      query: 'ahmet',
      result: AuditResult.denied,
      action: 'command.denied',
      userId: 'U',
    ),
    answer: _page('AuditLog'),
    query: {
      'q': 'ahmet',
      'result': 'denied',
      'action': 'command.denied',
      'user_id': 'U',
    },
  ),
];

void main() {
  late SessionManager session;
  late FakeHttp http;
  late Repositories api;

  setUp(() async {
    session = SessionManager(MemorySecureStore());
    await session.open(AuthResponse.fromJson(Json(authJson('1'))));
    http = FakeHttp((_) => jsonAnswer(200, null));
    api = Repositories.api(
      ApiClient(
        baseUrl: Uri.parse('https://api.serverhelm.test'),
        session: session,
        adapter: http,
      ),
    );
  });

  for (final entry in _calls) {
    test('${entry.endpoint} is called as documented', () async {
      http.answer = (_) => entry.answer == null
          ? jsonAnswer(204, null)
          : jsonAnswer(200, entry.answer);

      final result = await entry.call(api);

      final request = http.requests.single;
      expect(request.call.replaceAll('ID', '{}'), entry.endpoint);
      expect(request.body, entry.body);
      expect(request.uri.queryParameters, entry.query);
      if (entry.answer != null) expect(result, isNotNull);

      // Only the endpoints of docs/11, Kimlik uçları, take no token.
      const public = [
        'POST /auth/register',
        'POST /auth/login',
        'POST /auth/logout',
        'POST /auth/forgot-password',
        'POST /auth/reset-password',
      ];
      expect(request.token == null, public.contains(entry.endpoint));
    });
  }

  test('every documented endpoint is covered', () {
    expect({
      for (final entry in _calls) entry.endpoint,
      'POST /auth/refresh',
      // A WebSocket, see terminal_repository_test.dart.
      'GET /terminal/{}/stream',
      // The app saves the preset and the permissions together.
      'PATCH /servers/{}/members/{}',
    }, _documentedEndpoints());
  });

  test('a page carries its cursor', () async {
    http.answer = (_) => jsonAnswer(200, _page('Alert'));

    final page = await api.alerts.alerts();

    expect(page.items, hasLength(1));
    expect(page.nextCursor, 'next');
  });
}
