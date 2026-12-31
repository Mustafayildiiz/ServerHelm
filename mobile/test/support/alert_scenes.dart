import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/services/push_service.dart';
import 'package:serverhelm/widgets/widgets.dart';

import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'fake_push.dart';
import 'server_http.dart';
import 'sharing_scenes.dart';
import 'test_app.dart';

/// Sample alerts besides [cpuAlert].
const offlineAlert = '80000000-0000-0000-0000-000000000002';
const diskAlert = '80000000-0000-0000-0000-000000000003'; // acknowledged
const minecraftAlert = '80000000-0000-0000-0000-000000000004'; // by the system
const ramAlert = '80000000-0000-0000-0000-000000000005'; // resolved by a user

/// Screens 10, 11 and 24 and their states. A name starts with the number in docs/17.
final alertScenes = <String, Scene>{
  '10-kurallar': _rules,
  '10-kurallar-ekle': (tester, size) async {
    final app = await _rules(tester, size);
    await app.addRule();
    return app;
  },
  '10-kurallar-ekle-servis': (tester, size) async {
    final app = await _rules(tester, size);
    await app.addRule();
    await app.tapChip(Strings.kindServiceDown);
    return app;
  },
  '10-kurallar-ekle-hatali': (tester, size) async {
    final app = await _rules(tester, size);
    await app.addRule();
    await app.enter(Strings.ruleThreshold('%'), '101');
    await app.enter(Strings.ruleMinutes, '0');
    await app.tapButton(Strings.save);
    return app;
  },
  '10-kurallar-duzenle': (tester, size) async {
    final app = await _rules(tester, size);
    await app.tapRule('CPU > %90 · 5 dk');
    return app;
  },
  '10-kurallar-onay-sil': (tester, size) async {
    final app = await _rules(tester, size);
    await app.tapRule('CPU > %90 · 5 dk');
    await app.tapButton(Strings.deleteRule);
    return app;
  },
  '10-kurallar-bos': (tester, size) => openWith(
    tester,
    size,
    ServerHttp(servers: [managedServerJson('s1')]),
    AppRoutes.alertRules,
  ),
  '10-kurallar-yukleniyor': (tester, size) =>
      openWith(tester, size, _loading(), AppRoutes.alertRules),
  '10-kurallar-hata': (tester, size) =>
      openWith(tester, size, _offline(), AppRoutes.alertRules),

  '11-uyarilar': (tester, size) => openAs(tester, size, AppRoutes.alerts),
  '11-uyarilar-izleyici': (tester, size) =>
      openAs(tester, size, AppRoutes.alerts, userId: viewerId),
  '11-uyarilar-onaylanan': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.alerts);
    await app.tapChip(Strings.filterAcknowledged);
    return app;
  },
  '11-uyarilar-cozulen': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.alerts);
    await app.tapChip(Strings.filterResolved);
    return app;
  },
  '11-uyarilar-bos': (tester, size) => openWith(
    tester,
    size,
    ServerHttp(servers: [serverJson('s1')]),
    AppRoutes.alerts,
  ),
  '11-uyarilar-yukleniyor': (tester, size) =>
      openWith(tester, size, _loading(), AppRoutes.alerts),
  '11-uyarilar-hata': (tester, size) =>
      openWith(tester, size, _offline(), AppRoutes.alerts),
  '11-uyarilar-devami-hata': (tester, size) => openWith(
    tester,
    size,
    ServerHttp(servers: [serverJson('s1')])
      ..on['GET /alerts'] = (request) =>
          request.uri.queryParameters['cursor'] == null
          ? jsonAnswer(200, {
              'items': [alertJson('a1')],
              'next_cursor': 'more',
            })
          : errorAnswer(500, 'internal', message: 'Bir şeyler ters gitti.'),
    AppRoutes.alerts,
  ),
  '11-bildirimler': (tester, size) async {
    final app = await openAs(tester, size, AppRoutes.alerts);
    await app.openNotifications();
    return app;
  },
  '11-bildirimler-bos': (tester, size) async {
    final app = await openWith(tester, size, ServerHttp(), AppRoutes.alerts);
    await app.openNotifications();
    return app;
  },
  '11-push-acik': (tester, size) async {
    final push = FakePush();
    final app = await TestApp.start(
      tester,
      size: size,
      session: TestSession.verified,
      push: push,
    );
    push.receive(cpuPush);
    await app.settle();
    return app;
  },

  '24-uyari-detayi': (tester, size) =>
      openAs(tester, size, AppRoutes.alert(cpuAlert)),
  '24-uyari-detayi-izleyici': (tester, size) =>
      openAs(tester, size, AppRoutes.alert(cpuAlert), userId: viewerId),
  '24-uyari-detayi-onaylandi': (tester, size) =>
      openAs(tester, size, AppRoutes.alert(diskAlert)),
  '24-uyari-detayi-cozuldu': (tester, size) =>
      openAs(tester, size, AppRoutes.alert(ramAlert)),
  '24-uyari-detayi-servis': (tester, size) =>
      openAs(tester, size, AppRoutes.alert(minecraftAlert)),
  '24-uyari-detayi-yukleniyor': (tester, size) =>
      openWith(tester, size, _loading(), AppRoutes.alert('a1')),
  '24-uyari-detayi-hata': (tester, size) =>
      openWith(tester, size, _offline(), AppRoutes.alert('a1')),
};

/// The example of docs/ekranlar/durum-push.png, about [cpuAlert].
const cpuPush = PushMessage(
  title: 'CPU %92',
  body: 'Atölye Mini PC · son 5 dakikadır %90 üzerinde',
  alertId: cpuAlert,
);

/// A server on which the user may do everything with alerts.
Map<String, Object?> managedServerJson(
  String id, {
  String name = 'Ev Sunucusu',
}) => serverJson(
  id,
  name: name,
  values: const {
    'capabilities': ['server.view', 'alert.ack', 'alert.manage'],
  },
);

extension AlertSteps on TestApp {
  Future<void> addRule() async {
    await tester.tap(find.bySemanticsLabel(Strings.addRule));
    await settle();
  }

  Finder rule(String summary) => find.widgetWithText(PermissionRow, summary);

  PermissionRow ruleRow(String summary, [int index = 0]) =>
      tester.widget(rule(summary).at(index));

  Future<void> tapRule(String summary) => tapCentered(find.text(summary).first);

  Future<void> toggleRule(String summary) => tapCentered(
    find.descendant(of: rule(summary).first, matching: find.byType(AppSwitch)),
  );

  Future<void> tapButton(String label) =>
      tapCentered(find.widgetWithText(AppButton, label).last);

  Finder toggle17(String label) => find.widgetWithText(ToggleRow, label);

  ToggleRow toggleRow(String label) => tester.widget(toggle17(label).last);

  Future<void> tapToggle(String label) => tapCentered(toggle17(label).last);

  /// Chooses the second part of the segment, which also has a number.
  Future<void> openNotifications() => tapCentered(
    find.descendant(
      of: find.bySubtype<Segment<Object?>>(),
      matching: find.textContaining(Strings.notifications),
    ),
  );

  Future<void> tapCentered(Finder target) async {
    await tester.pumpAndSettle();
    // In the middle: the bars cover the edges.
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await settle();
  }
}

Future<TestApp> openAs(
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

Future<TestApp> openWith(
  WidgetTester tester,
  Size size,
  ServerHttp http,
  String path, {
  FakePush? push,
}) async {
  final app = await TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    http: http,
    push: push,
  );
  // The overview has loaded a part of the same.
  http.requests.clear();
  await app.go(path);
  return app;
}

Future<TestApp> _rules(WidgetTester tester, Size size) =>
    openAs(tester, size, AppRoutes.alertRules);

const _calls = [
  'GET /servers',
  'GET /alerts',
  'GET /alerts/a1',
  'GET /servers/s1/alert-rules',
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
