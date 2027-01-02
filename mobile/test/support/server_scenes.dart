import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/widgets/widgets.dart';

import 'api_docs.dart';
import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'fake_releases.dart';
import 'fake_scanner.dart';
import 'server_http.dart';
import 'test_app.dart';

/// Screens 3 to 6 and their states. A name starts with the number in docs/17.
final serverScenes = <String, Scene>{
  '03-genel': _start,
  '03-genel-ikinci-kart': (tester, size) async {
    final app = await _start(tester, size);
    await app.swipeCards();
    return app;
  },
  '03-genel-son-kart': (tester, size) async {
    final app = await _start(tester, size);
    await app.swipeCards(times: 2);
    return app;
  },
  '03-genel-yeni-surum': (tester, size) => TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    preferences: newVersion,
  ),
  '03-genel-yeni-surum-bos': (tester, size) => TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    http: ServerHttp(),
    preferences: newVersion,
  ),
  '03-genel-bekleyen': (tester, size) async {
    final app = await _start(tester, size);
    _revokeAgent(app, homeServer);
    await app.go(AppRoutes.servers);
    await app.go(AppRoutes.home);
    return app;
  },
  '03-genel-cok-sunucu': _manyServers,
  '03-genel-cok-sunucu-son': (tester, size) async {
    final app = await _manyServers(tester, size);
    await app.swipeCards(times: 4);
    return app;
  },
  '03-genel-tek-sunucu': (tester, size) => _startWith(
    tester,
    size,
    ServerHttp(servers: [serverJson('s1', values: _calm)]),
  ),
  '03-genel-uyari-yok': (tester, size) => _startWith(
    tester,
    size,
    ServerHttp(
      servers: [
        serverJson('s1', values: _calm),
        serverJson('s2', name: 'Depo', values: const {'latest_metrics': null}),
      ],
    ),
  ),
  '03-genel-pil': (tester, size) =>
      _startWith(tester, size, ServerHttp(servers: [_onBattery()])),
  '03-genel-izleyici': (tester, size) => TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    userId: viewerId,
  ),
  '03-genel-komut': (tester, size) => _startWith(
    tester,
    size,
    ServerHttp(
      servers: [
        serverJson(
          's1',
          values: {
            ..._calm,
            'capabilities': ['server.view', 'service.view', 'audit.read'],
          },
        ),
      ],
      services: [
        serviceJson(
          'v1',
          name: 'home-assistant-companion',
          active: activeJson(commandJson('c1', action: 'restart')),
        ),
        serviceJson('v2', name: 'nextcloud', status: 'stopped'),
      ],
      commands: [
        commandJson('c1', action: 'restart'),
        commandJson('c2', action: 'start', status: 'rejected'),
      ],
    ),
  ),
  '03-genel-cam-kapali': (tester, size) => TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    preferences: const {'appearance.glass': false},
  ),
  '03-genel-duzenle': (tester, size) async {
    final app = await _start(tester, size);
    final pencil = find.bySemanticsLabel(
      Strings.editServerNamed('Ev Sunucusu'),
    );
    // In the middle: the header row covers the edge.
    await Scrollable.ensureVisible(tester.element(pencil), alignment: 0.5);
    await tester.pump();
    await tester.tap(pencil);
    await app.settle();
    expect(find.byType(GlassSheet), findsOneWidget);
    return app;
  },
  '03-genel-bos': (tester, size) => _startWith(tester, size, ServerHttp()),
  '03-genel-yukleniyor': (tester, size) => _startWith(tester, size, _loading()),
  '03-genel-hata': (tester, size) => _startWith(tester, size, _offline()),
  '03-genel-uyari-hatasi': (tester, size) => _startWith(
    tester,
    size,
    ServerHttp(
      servers: [
        serverJson('s1', health: 'warning', values: {'open_alert_count': 2}),
      ],
    )..on['GET /alerts'] = noConnection,
  ),

  '04-sunucular': _list,
  '04-sunucular-bekleyen': (tester, size) async {
    final app = await _start(tester, size);
    _revokeAgent(app, workshopServer);
    await _openList(app);
    await tester.tap(find.widgetWithText(AppFilterChip, Strings.filterPending));
    await app.settle();
    return app;
  },
  '04-sunucular-menu': (tester, size) async {
    final app = await _list(tester, size);
    // A floating button in portrait, in the header row in landscape.
    await tester.tap(find.bySemanticsLabel(Strings.titleAddServer));
    await app.settle();
    return app;
  },
  '04-sunucular-sonuc-yok': (tester, size) async {
    final app = await _list(tester, size);
    await tester.enterText(find.byType(TextField), 'depo');
    await tester.pump(const Duration(milliseconds: 300));
    await app.settle();
    return app;
  },
  '04-sunucular-bos': (tester, size) async =>
      _openList(await _startWith(tester, size, ServerHttp())),
  '04-sunucular-yukleniyor': (tester, size) async =>
      _openList(await _startWith(tester, size, _loading())),
  '04-sunucular-hata': (tester, size) async =>
      _openList(await _startWith(tester, size, _offline())),

  '05-sunucu-ekle': _add,
  '05-sunucu-ekle-hatali': (tester, size) async {
    final app = await _add(tester, size);
    await app.tap(Strings.continueAction);
    return app;
  },
  '05-eslestir': _pair,
  '05-eslestir-kod': (tester, size) async {
    final app = await _pair(tester, size);
    await app.enter(Strings.pairingCode, FakeBackend.pairingCode);
    return app;
  },
  '05-eslestir-kamera': (tester, size) async {
    final app = await _pair(tester, size);
    await app.tap(Strings.openCamera);
    return app;
  },
  '05-eslestir-izin-yok': (tester, size) async {
    final app = await _pair(tester, size, grants: false);
    await app.tap(Strings.openCamera);
    return app;
  },
  '05-eslestir-hatali': (tester, size) async {
    final app = await _pair(tester, size);
    await app.enter(Strings.pairingCode, 'ABCD-2345');
    await app.tap(Strings.pair);
    return app;
  },

  '06-detay': (tester, size) => _detail(tester, size, homeServer),
  '06-detay-pil': (tester, size) async {
    final app = await _startWith(
      tester,
      size,
      ServerHttp(servers: [_onBattery()]),
    );
    await app.go(AppRoutes.server('s1'));
    return app;
  },
  '06-detay-pilsiz': (tester, size) => _detail(tester, size, workshopServer),
  '06-detay-operator': (tester, size) =>
      _detail(tester, size, homeServer, userId: operatorId),
  '06-detay-cevrimdisi': (tester, size) => _detail(tester, size, nasServer),
  '06-detay-bekleyen': (tester, size) async {
    final app = await _start(tester, size);
    _revokeAgent(app, homeServer);
    await app.go(AppRoutes.server(homeServer));
    return app;
  },
  '06-detay-baglaniyor': (tester, size) async {
    final app = await _pair(tester, size);
    await app.enter(Strings.pairingCode, FakeBackend.pairingCode);
    await app.tap(Strings.pair);
    return app;
  },
  '06-detay-menu': (tester, size) async {
    final app = await _detail(tester, size, homeServer);
    await tester.tap(find.bySemanticsLabel(Strings.more));
    await app.settle();
    return app;
  },
  '06-detay-duzenle': (tester, size) async {
    final app = await _detail(tester, size, homeServer);
    await app.tap(Strings.editServer);
    return app;
  },
  '06-detay-iptal-onayi': (tester, size) async {
    final app = await _detail(tester, size, homeServer);
    await tester.tap(find.bySemanticsLabel(Strings.more));
    await app.settle();
    await app.tap(Strings.revokeAgent);
    return app;
  },
  '06-detay-silme-onayi': (tester, size) async {
    final app = await _detail(tester, size, homeServer);
    await app.tap(Strings.deleteServer);
    await app.enter(Strings.serverName, 'Ev Sunucusu');
    return app;
  },
  '06-detay-hata': (tester, size) async {
    final app = await _startWith(tester, size, _offline());
    await app.go(AppRoutes.server('s1'));
    return app;
  },
};

Future<TestApp> _start(
  WidgetTester tester,
  Size size, {
  String userId = ownerId,
  FakeScanner? scanner,
}) => TestApp.start(
  tester,
  size: size,
  session: TestSession.verified,
  userId: userId,
  scanner: scanner,
);

/// Five servers, one in every state, without an alert.
Future<TestApp> _manyServers(WidgetTester tester, Size size) => _startWith(
  tester,
  size,
  ServerHttp(
    servers: [
      for (final (i, (name, health)) in const [
        ('Ev Sunucusu', 'ok'),
        ('Atölye Mini PC', 'warning'),
        ('Atölye NAS', 'offline'),
        ('Yazlıktaki güvenlik kameralarının kayıt sunucusu', 'ok'),
        ('Yeni sunucu', 'pending'),
      ].indexed)
        serverJson('s$i', name: name, health: health, values: _calm),
    ],
  ),
);

const _calm = {
  'open_alert_count': 0,
  'capabilities': ['server.view', 'server.manage', 'service.view'],
};

Future<TestApp> _startWith(WidgetTester tester, Size size, ServerHttp http) =>
    TestApp.start(
      tester,
      size: size,
      session: TestSession.verified,
      http: http,
    );

/// Never answers.
ServerHttp _loading() {
  final http = ServerHttp();
  for (final call in ['GET /servers', 'GET /alerts']) {
    http.on[call] = (_) => Completer<Never>().future;
  }
  return http;
}

ServerHttp _offline() {
  final http = ServerHttp();
  for (final call in ['GET /servers', 'GET /servers/s1', 'GET /alerts']) {
    http.on[call] = noConnection;
  }
  return http;
}

Future<TestApp> _list(WidgetTester tester, Size size) async =>
    _openList(await _start(tester, size));

Future<TestApp> _openList(TestApp app) async {
  await app.go(AppRoutes.servers);
  return app;
}

Future<TestApp> _add(WidgetTester tester, Size size) async {
  final app = await _list(tester, size);
  await app.push(AppRoutes.addServer);
  return app;
}

Future<TestApp> _pair(
  WidgetTester tester,
  Size size, {
  bool grants = true,
}) async {
  final app = await _start(tester, size, scanner: FakeScanner(grants: grants));
  _revokeAgent(app, homeServer);
  await app.go(AppRoutes.pairServer(homeServer));
  return app;
}

Future<TestApp> _detail(
  WidgetTester tester,
  Size size,
  String server, {
  String userId = ownerId,
}) async {
  final app = await _start(tester, size, userId: userId);
  await app.go(AppRoutes.server(server));
  return app;
}

Map<String, Object?> _onBattery() => serverJson(
  's1',
  values: {
    'system': {
      ...documentedExample('ServerSystem'),
      'ping_ms': 186,
      'power': {
        'on_battery': true,
        'battery_pct': 64,
        'battery_health_pct': 73,
      },
    },
  },
);

void _revokeAgent(TestApp app, String server) {
  final backend = app.backend!;
  backend.agentRevoked(backend.find(backend.servers, server));
}
