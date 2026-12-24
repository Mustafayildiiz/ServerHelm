import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'server_http.dart';
import 'test_app.dart';

/// Screens 7 to 9 and their states. A name starts with the number in docs/17.
final serviceScenes = <String, Scene>{
  '07-metrikler': (tester, size) =>
      _open(tester, size, AppRoutes.metrics(homeServer)),
  '07-metrikler-1-saat': (tester, size) async {
    final app = await _open(tester, size, AppRoutes.metrics(homeServer));
    await app.tap(Strings.rangeHour);
    return app;
  },
  '07-metrikler-sicaklik-yok': (tester, size) => _openWith(
    tester,
    size,
    ServerHttp()
      ..metrics = metricsJson([
        for (final (minutes, cpu) in [(900, 35), (600, 60), (0, 92)])
          pointJson(
            tester.binding.clock.now().subtract(Duration(minutes: minutes)),
            cpu: cpu,
            temperature: null,
          ),
      ], bucketSeconds: 10800),
    AppRoutes.metrics('s1'),
  ),
  '07-metrikler-bos': (tester, size) => _openWith(
    tester,
    size,
    ServerHttp()..metrics = metricsJson([]),
    AppRoutes.metrics('s1'),
  ),
  '07-metrikler-yukleniyor': (tester, size) =>
      _openWith(tester, size, _loading(), AppRoutes.metrics('s1')),
  '07-metrikler-hata': (tester, size) =>
      _openWith(tester, size, _offline(), AppRoutes.metrics('s1')),

  '08-servisler': (tester, size) =>
      _open(tester, size, AppRoutes.services(homeServer)),
  '08-servisler-durumlar': (tester, size) =>
      _open(tester, size, AppRoutes.services(workshopServer)),
  '08-servisler-komut': (tester, size) =>
      _open(tester, size, AppRoutes.services(nasServer)),
  '08-servisler-filtre': (tester, size) async {
    final app = await _open(tester, size, AppRoutes.services(homeServer));
    await tester.tap(find.bySemanticsLabel(Strings.filter));
    await app.settle();
    return app;
  },
  '08-servisler-bos': (tester, size) =>
      _openWith(tester, size, ServerHttp(), AppRoutes.services('s1')),
  '08-servisler-yukleniyor': (tester, size) =>
      _openWith(tester, size, _loading(), AppRoutes.services('s1')),
  '08-servisler-hata': (tester, size) =>
      _openWith(tester, size, _offline(), AppRoutes.services('s1')),

  '09-servis': (tester, size) async {
    final app = await _service(tester, size);
    await app.tap(Strings.fetchLog);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
    }
    return app;
  },
  '09-servis-log-yok': _service,
  '09-servis-operator': (tester, size) =>
      _service(tester, size, userId: operatorId),
  '09-servis-izleyici': (tester, size) =>
      _service(tester, size, userId: viewerId),
  '09-servis-onay-durdur': (tester, size) async {
    final app = await _service(tester, size);
    await _press(app, Strings.actionStop);
    return app;
  },
  '09-servis-komut': (tester, size) async {
    final app = await _service(tester, size);
    await _press(app, Strings.actionRestart);
    await app.tap(Strings.actionRestart);
    return app;
  },
  '09-servis-403': (tester, size) async {
    final app = await _service(tester, size, userId: operatorId);
    app.backend!.permissions[(homeServer, operatorId)] = [];
    await _press(app, Strings.actionStop);
    await app.tap(Strings.actionStop);
    return app;
  },
  '09-servis-kaldirilmis': (tester, size) => _openWith(
    tester,
    size,
    ServerHttp(
      servers: [serverJson('s1')],
      services: [serviceJson('v1', name: 'grafana', status: 'missing')],
    ),
    AppRoutes.service('v1'),
  ),
  '09-servis-yukleniyor': (tester, size) =>
      _openWith(tester, size, _loading(), AppRoutes.service('v1')),
  '09-servis-hata': (tester, size) =>
      _openWith(tester, size, _offline(), AppRoutes.service('v1')),
};

Future<TestApp> _open(
  WidgetTester tester,
  Size size,
  String path, {
  String userId = ownerId,
}) async {
  final app = await TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    userId: userId,
  );
  await app.go(path);
  return app;
}

Future<TestApp> _openWith(
  WidgetTester tester,
  Size size,
  ServerHttp http,
  String path,
) async {
  final app = await TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    http: http,
  );
  await app.go(path);
  return app;
}

Future<TestApp> _service(
  WidgetTester tester,
  Size size, {
  String userId = ownerId,
}) => _open(tester, size, AppRoutes.service(minecraft), userId: userId);

Future<void> _press(TestApp app, String label) async {
  await app.tester.tap(
    find.byWidgetPredicate(
      (widget) => widget is AppIconButton && widget.label == label,
    ),
  );
  await app.settle();
}

const _calls = [
  'GET /servers/s1',
  'GET /servers/s1/metrics',
  'GET /servers/s1/services',
  'GET /services/v1',
];

/// Never answers.
ServerHttp _loading() {
  final http = ServerHttp();
  for (final call in _calls) {
    http.on[call] = (_) => Completer<Never>().future;
  }
  return http;
}

ServerHttp _offline() {
  final http = ServerHttp();
  for (final call in _calls) {
    http.on[call] = noConnection;
  }
  return http;
}
