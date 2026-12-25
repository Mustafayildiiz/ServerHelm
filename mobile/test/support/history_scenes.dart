import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';

import 'alert_scenes.dart';
import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'server_http.dart';
import 'test_app.dart';

/// Screens 15 and 16 and their states. A name starts with the number in docs/17.
final historyScenes = <String, Scene>{
  '15-raporlar': (tester, size) =>
      openAs(tester, size, AppRoutes.reports(homeServer)),
  '15-raporlar-90-gun': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.reports(homeServer));
    await app.tap(Strings.days(90));
    return app;
  },
  // The longest values.
  '15-raporlar-yogun': (tester, size) => openWith(
    tester,
    size,
    ServerHttp(servers: [serverJson('s1')])
      ..report = reportJson(
        [for (var day = 0; day < 30; day++) day * day % 97 * 12],
        values: {
          'uptime_pct': 100,
          'offline_seconds': 47 * 3600 + 1800,
          'commands': {
            'total': 12840,
            'succeeded': 12000,
            'failed': 840,
            'denied': 1024,
          },
          'alerts': {'opened': 1408, 'resolved': 1399},
        },
      ),
    AppRoutes.reports('s1'),
  ),
  '15-raporlar-veri-yok': (tester, size) => openWith(
    tester,
    size,
    ServerHttp(servers: [serverJson('s1', health: 'pending')])
      ..report = reportJson(
        List.filled(30, 0),
        values: {
          'uptime_pct': null,
          'offline_seconds': 0,
          'commands': {'total': 0, 'succeeded': 0, 'failed': 0, 'denied': 0},
          'alerts': {'opened': 0, 'resolved': 0},
        },
      ),
    AppRoutes.reports('s1'),
  ),
  '15-raporlar-yetkisiz': (tester, size) =>
      openAs(tester, size, AppRoutes.reports(homeServer), userId: viewerId),
  '15-raporlar-yukleniyor': (tester, size) =>
      openWith(tester, size, _loading(), AppRoutes.reports('s1')),
  '15-raporlar-hata': (tester, size) =>
      openWith(tester, size, _offline(), AppRoutes.reports('s1')),
};

const _calls = ['GET /servers/s1/reports', 'GET /servers/s1/audit-logs'];

/// Never answers.
ServerHttp _loading() {
  final http = ServerHttp(servers: [serverJson('s1')]);
  for (final call in _calls) {
    http.on[call] = (_) => Completer<Never>().future;
  }
  return http;
}

ServerHttp _offline() {
  final http = ServerHttp(servers: [serverJson('s1')]);
  for (final call in _calls) {
    http.on[call] = noConnection;
  }
  return http;
}
