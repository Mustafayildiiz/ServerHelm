import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import 'alert_scenes.dart';
import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'server_http.dart';
import 'sharing_scenes.dart';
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

  '16-denetim': (tester, size) =>
      openAs(tester, size, AppRoutes.audit(homeServer)),
  '16-denetim-reddedilen': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.audit(homeServer));
    await app.tapChip(Strings.filterDenied);
    return app;
  },
  '16-denetim-sonu': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.audit(homeServer));
    await app.scrollToEnd();
    return app;
  },
  // Names as long as docs/11 allows them.
  '16-denetim-uzun-adlar': (tester, size) => openWith(
    tester,
    size,
    ServerHttp(servers: [serverJson('s1')])
      ..auditLogs = [
        auditJson(
          'l1',
          actor: longName,
          action: 'service_permission.updated',
          result: 'success',
          metadata: {
            'member_name': longName,
            'service_name': 'home-assistant-with-a-very-long-container-name',
          },
          time: tester.binding.clock.now(),
        ),
        auditJson(
          'l2',
          actor: null,
          action: 'server.teleported',
          result: 'postponed',
          time: tester.binding.clock.now(),
          values: const {'target_type': null, 'target_id': null},
        ),
        auditJson(
          'l3',
          action: 'command.finished',
          result: 'failed',
          metadata: const {
            'service_name': 'jellyfin',
            'action': 'restart',
            'status': 'timeout',
          },
          time: DateTime(2013, 12, 12, 12),
        ),
      ],
    AppRoutes.audit('s1'),
  ),
  '16-denetim-filtre': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.audit(homeServer));
    await app.openFilter();
    return app;
  },
  '16-denetim-filtre-secili': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.audit(homeServer));
    await app.openFilter();
    await app.pickToday(Strings.filterStart);
    await app.pickToday(Strings.filterEnd);
    await app.tapChip(operatorName);
    return app;
  },
  '16-denetim-filtre-etkin': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.audit(homeServer));
    await app.openFilter();
    await app.tapChip(operatorName);
    await app.tapButton(Strings.apply);
    return app;
  },
  '16-denetim-filtre-uyeler-hata': (tester, size) async {
    final app = await openWith(
      tester,
      size,
      ServerHttp(
        servers: [
          serverJson(
            's1',
            values: const {
              'capabilities': ['server.view', 'audit.read', 'member.manage'],
            },
          ),
        ],
      )..on['GET /servers/s1/members'] = noConnection,
      AppRoutes.audit('s1'),
    );
    await app.openFilter();
    return app;
  },
  '16-denetim-bos': (tester, size) =>
      openAs(tester, size, AppRoutes.audit(nasServer)),
  '16-denetim-yetkisiz': (tester, size) =>
      openAs(tester, size, AppRoutes.audit(homeServer), userId: viewerId),
  '16-denetim-yukleniyor': (tester, size) =>
      openWith(tester, size, _loading(), AppRoutes.audit('s1')),
  '16-denetim-hata': (tester, size) =>
      openWith(tester, size, _offline(), AppRoutes.audit('s1')),
  '16-denetim-devami-hata': (tester, size) async {
    final app = await openWith(
      tester,
      size,
      ServerHttp(servers: [serverJson('s1')])
        ..on['GET /servers/s1/audit-logs'] = (request) =>
            request.uri.queryParameters['cursor'] == null
            ? jsonAnswer(200, {
                'items': [auditJson('l1', time: tester.binding.clock.now())],
                'next_cursor': 'more',
              })
            : errorAnswer(500, 'internal', message: 'Bir şeyler ters gitti.'),
      AppRoutes.audit('s1'),
    );
    return app;
  },
};

/// The system's date picker on top of the filter sheet. Only for pictures: its days are
/// smaller than what the app itself allows for a tap.
final datePickerScenes = <String, Scene>{
  '16-denetim-tarih': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.audit(homeServer));
    await app.openFilter();
    await app.tap(Strings.filterStart);
    return app;
  },
};

/// 80 characters.
final longName = 'Abdurrahman Selahattin ' * 3 + 'Karaosman'.padRight(11, 'g');

extension HistorySteps on TestApp {
  Future<void> openFilter() async {
    await tester.tap(find.bySemanticsLabel(RegExp('^${Strings.filter}')));
    await settle();
  }

  /// Chooses today in the date picker behind the row with this [label].
  Future<void> pickToday(String label) => pickDay(label, now);

  /// The [day] has to be in this month.
  Future<void> pickDay(String label, DateTime day) async {
    await tap(label);
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('${day.day}'),
      ),
    );
    await tester.pumpAndSettle();
    await confirmDate();
  }

  Future<void> confirmDate() async {
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('Tamam'),
      ),
    );
    await settle();
  }

  /// Loads every page of the list on the screen.
  Future<void> scrollToEnd() async {
    final list = find
        .descendant(
          of: find.byType(AppPageList).last,
          matching: find.byType(Scrollable),
        )
        .first;
    for (var i = 0; i < 40; i++) {
      final position = tester.state<ScrollableState>(list).position;
      if (position.pixels >= position.maxScrollExtent) break;
      position.jumpTo(position.maxScrollExtent);
      await settle();
    }
  }
}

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
