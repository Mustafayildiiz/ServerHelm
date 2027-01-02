import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/home_widgets/widget_target.dart';
import 'package:serverhelm/home_widgets/widget_updater.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/repositories/repositories.dart';
import 'package:serverhelm/services/api_client.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/services/session_lock.dart';

import '../support/fake_home_widgets.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';

const _alerts = {'id': 1, 'kind': 'alerts'};
const _server = {'id': 2, 'kind': 'server', 'server_id': 's1'};
const _services = {
  'id': 3,
  'kind': 'services',
  'server_id': 's1',
  'services': [
    {'id': 'v1', 'name': 'minecraft'},
    {'id': 'v2', 'name': 'jellyfin'},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeHomeWidgets phone;
  late FakeHttp http;
  late MemorySecureStore store;
  late MemorySessionLock lock;
  late SessionManager session;
  late WidgetUpdater updater;
  late DateTime now;
  late Map<String, Answer> answers;

  final ids = [_alerts, _server, _services];

  setUp(() async {
    phone = FakeHomeWidgets(widgets: ids);
    now = DateTime(2026, 1, 31, 14, 32);
    answers = {
      'GET /servers': (_) => jsonAnswer(200, {
        'items': [
          serverJson(
            's1',
            values: {
              'capabilities': ['server.view', 'service.view'],
              'open_alert_count': 2,
              'booted_at': '2026-01-19T09:00:00Z',
              'latest_metrics': {
                'ts': '2026-01-31T11:31:40Z',
                'cpu_pct': 34.4,
                'mem_pct': 85,
                'disk_pct': 93,
                'temp_c': 54,
              },
            },
          ),
        ],
      }),
      'GET /alerts': (_) => jsonAnswer(200, {
        'items': [
          alertJson(
            'a1',
            title: 'nextcloud durdu',
            values: {
              'opened_at': DateTime(
                2026,
                1,
                31,
                14,
                19,
              ).toUtc().toIso8601String(),
            },
          ),
        ],
        'next_cursor': null,
      }),
      'GET /servers/s1/services': (_) => jsonAnswer(200, {
        'items': [
          serviceJson('v1', status: 'stopped'),
          serviceJson('v2', name: 'jellyfin'),
        ],
      }),
    };
    http = FakeHttp(
      (request) =>
          (answers['${request.method} ${request.path}'] ??
          (_) => errorAnswer(404, 'not_found'))(request),
    );
    store = MemorySecureStore();
    lock = MemorySessionLock();
    session = SessionManager(store, lock: lock);
    await session.open(AuthResponse.fromJson(Json(authJson('1'))));
    final repositories = Repositories.api(
      ApiClient(
        baseUrl: Uri.parse('https://api.serverhelm.test'),
        session: session,
        adapter: http,
      ),
    );
    updater = WidgetUpdater(
      session: session,
      repositories: () => repositories,
      now: () => now,
      pause: (time) async => now = now.add(time),
    );
  });

  void serve(Map<String, Object?> server) =>
      answers['GET /servers'] = (_) => jsonAnswer(200, {
        'items': [server],
      });

  void serveServices(List<Map<String, Object?>> services) =>
      answers['GET /servers/s1/services'] = (_) =>
          jsonAnswer(200, {'items': services});

  Map<Object?, Object?> row(int index) =>
      (phone.views![3]!['rows']! as List<Object?>)[index]!
          as Map<Object?, Object?>;

  test('without a widget nothing is loaded', () async {
    phone.widgets = const [];
    await updater.update();
    expect(http.calls, isEmpty);
    expect(phone.calls, isEmpty);
  });

  test('shows alerts, a server and its services', () async {
    await updater.update();

    expect(phone.views![1], {
      'type': 'alerts',
      'count': '2',
      'title': 'nextcloud durdu',
      'text': 'Ev Sunucusu, 14:19',
      'target': 'alerts',
    });
    final server = phone.views![2]!;
    expect(server['icon'], 'success');
    expect(server['status'], Strings.healthOk);
    expect(server['detail'], contains('54 °C'));
    expect(
      [
        for (final meter in server['meters']! as List<Object?>)
          if (meter case {
            'value': final String value,
            'level': final String level,
          })
            (value, level),
      ],
      [('%34', 'normal'), ('%85', 'warning'), ('%93', 'error')],
    );
    expect(row(0)['label'], Strings.statusStopped);
    expect(row(0)['can_start'], isTrue);
    expect(row(1)['label'], Strings.statusRunning);
    expect(row(1)['can_start'], isFalse);
  });

  test('the only alert opens itself, and none is said so', () async {
    serve(serverJson('s1', values: {'open_alert_count': 1}));
    await updater.update();
    expect(phone.views![1]!['target'], 'alert:a1');

    serve(serverJson('s1', values: {'open_alert_count': 0}));
    await updater.update();
    expect(phone.views![1]!['title'], Strings.widgetNoAlerts);
    expect(phone.views![1]!['count'], '');
  });

  test('an offline server has no values and nothing to start', () async {
    serve(
      serverJson(
        's1',
        health: 'offline',
        values: const {
          'capabilities': ['service.view'],
        },
      ),
    );
    await updater.update();
    final server = phone.views![2]!;
    expect(server['detail'], Strings.healthOffline);
    expect(
      [
        for (final meter in server['meters']! as List<Object?>)
          (meter! as Map<Object?, Object?>)['value'],
      ],
      ['-', '-', '-'],
    );
    expect(row(0)['can_start'], isFalse);
  });

  test('a tall widget also shows ping and power, if they are known', () async {
    await updater.update();
    expect(phone.views![2]!['facts'], isEmpty);
    const system = {
      'ping_ms': 42,
      'power': {'on_battery': true, 'battery_pct': 64},
    };
    serve({...serverJson('s1'), 'system': system});
    await updater.update();
    expect(phone.views![2]!['facts'], [
      {'label': Strings.ping, 'value': '42 ms'},
      {'label': Strings.power, 'value': Strings.onBattery('%64')},
    ]);
    serve({...serverJson('s1', health: 'offline'), 'system': system});
    await updater.update();
    expect(phone.views![2]!['facts'], isEmpty);
  });

  test('a pending server shows its state', () async {
    serve(serverJson('s1', health: 'pending'));
    await updater.update();
    expect(phone.views![2]!['icon'], 'clock');
    expect(phone.views![2]!['status'], Strings.healthPending);
  });

  test('start needs the permission and no active command', () async {
    serveServices([
      serviceJson('v1', status: 'stopped', capabilities: const []),
      serviceJson(
        'v2',
        name: 'jellyfin',
        status: 'stopped',
        active: activeJson(commandJson('c1', action: 'start')),
      ),
    ]);
    await updater.update();
    expect(row(0)['can_start'], isFalse);
    expect(row(1)['can_start'], isFalse);
    expect(row(1)['label'], Strings.widgetStarting);
  });

  test('a service that is gone keeps its name', () async {
    serveServices([serviceJson('v1')]);
    await updater.update();
    expect(row(1)['name'], 'jellyfin');
    expect(row(1)['label'], Strings.statusMissing);
    expect(row(1)['can_start'], isFalse);
  });

  test('without access the widget says so', () async {
    answers['GET /servers'] = (_) => jsonAnswer(200, {'items': <Object?>[]});
    await updater.update();
    for (final id in [2, 3]) {
      expect(phone.views![id]!['title'], Strings.widgetNoAccess);
      expect(phone.views![id]!['target'], 'servers');
    }
  });

  test('a failed update keeps the old values', () async {
    await updater.update();
    phone.calls.clear();
    answers['GET /servers'] = noConnection;
    await updater.update();
    expect(phone.calls, isEmpty);
    expect(phone.views, hasLength(3));
  });

  test('services that fail leave the other widgets alone', () async {
    answers['GET /servers/s1/services'] = (_) => errorAnswer(500, 'internal');
    await updater.update();
    expect(phone.views!.keys, [1, 2]);
  });

  test('signed out, the widgets ask to sign in', () async {
    session.close();
    await updater.update();
    expect(phone.names, ['clear']);
    expect(http.calls, isEmpty);
  });

  test('a sign-out in the app during the update of the job wins', () async {
    final app = SessionManager(store, lock: lock);
    await app.restore();
    final servers = answers['GET /servers']!;
    answers['GET /servers'] = (request) async {
      app.close();
      await app.stored;
      return servers(request);
    };
    await updater.update();
    expect(phone.names, ['clear']);
    expect(phone.views, isNull);
  });

  test('an unreadable session is not a sign-out', () async {
    final broken = SessionManager(_UnreadableStore());
    await broken.restore();
    await WidgetUpdater(
      session: broken,
      repositories: () => throw StateError('no request'),
    ).update();
    expect(phone.calls, isEmpty);
  });

  group('start', () {
    Map<String, Object?> command(String status) =>
        commandJson('c1', action: 'start', status: status);

    Iterable<Object?> keys() => http.requests
        .where((request) => request.call == 'POST /services/v1/commands')
        .map((request) => (request.body! as Map)['idempotency_key']);

    bool failed() =>
        (phone.calls.last.$2! as Map<Object?, Object?>)['failed']! as bool;

    setUp(() {
      answers['POST /services/v1/commands'] = (_) =>
          jsonAnswer(202, command('queued'));
      answers['GET /commands/c1'] = (_) =>
          jsonAnswer(200, command('succeeded'));
    });

    Future<void> start() => updater.start(serviceId: 'v1', key: 'key-1');

    test('follows the command, then shows the new state', () async {
      var polls = 0;
      answers['GET /commands/c1'] = (_) {
        if (++polls == 3) serveServices([serviceJson('v1')]);
        return jsonAnswer(200, command(polls < 3 ? 'sent' : 'succeeded'));
      };
      await start();
      expect(polls, 3);
      expect(row(0)['label'], Strings.statusRunning);
      // The row says "Başlatılıyor…" until the values are there.
      expect(phone.names, ['save', 'endStart']);
      expect(failed(), isFalse);
      expect(keys(), ['key-1']);
    });

    test('a lost answer is asked for again with the same key', () async {
      final answer = answers['POST /services/v1/commands']!;
      var isFirst = true;
      answers['POST /services/v1/commands'] = (request) {
        if (!isFirst) return answer(request);
        isFirst = false;
        return noConnection(request);
      };
      await start();
      expect(keys(), ['key-1', 'key-1']);
      expect(failed(), isFalse);
    });

    test('a failed command is said so', () async {
      answers['GET /commands/c1'] = (_) => jsonAnswer(200, command('failed'));
      await start();
      expect(failed(), isTrue);
    });

    test('without a connection it fails', () async {
      answers.updateAll((_, _) => noConnection);
      await start();
      expect(phone.names, ['endStart']);
      expect(failed(), isTrue);
    });

    test('is followed for a minute', () async {
      answers['GET /commands/c1'] = (_) => jsonAnswer(200, command('sent'));
      final begin = now;
      await start();
      expect(now.difference(begin), const Duration(seconds: 60));
      expect(failed(), isFalse);
    });

    test('a permission that was taken away removes the button', () async {
      answers['POST /services/v1/commands'] = (_) =>
          errorAnswer(403, 'forbidden');
      serveServices([
        serviceJson('v1', status: 'stopped', capabilities: const []),
      ]);
      await start();
      expect(row(0)['can_start'], isFalse);
      expect(failed(), isFalse);
    });
  });

  test('targets open only pages of the app', () {
    expect(WidgetTarget.routeOf('server:s1'), AppRoutes.server('s1'));
    expect(WidgetTarget.routeOf('services:s1'), AppRoutes.services('s1'));
    expect(WidgetTarget.routeOf('service:v1'), AppRoutes.service('v1'));
    expect(WidgetTarget.routeOf('alert:a1'), AppRoutes.alert('a1'));
    expect(WidgetTarget.routeOf('alerts'), AppRoutes.alerts);
    for (final text in ['', 'server:', 'server:../x', 'settings', '/servers']) {
      expect(WidgetTarget.routeOf(text), isNull, reason: text);
    }
  });
}

class _UnreadableStore extends MemorySecureStore {
  @override
  Future<String?> read(String key) => throw Exception('test');
}
