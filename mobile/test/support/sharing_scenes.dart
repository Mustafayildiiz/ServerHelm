import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/widgets/widgets.dart';

import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'server_http.dart';
import 'test_app.dart';

/// Names of the sample members.
const ownerName = 'Mustafa Yıldız';
const adminName = 'Levent Yıldız';
const operatorName = 'Emre Tiryaki';
const viewerName = 'Akif Güneş';

/// Screens 12 to 14 and 25 and their states. A name starts with the number in docs/17.
final sharingScenes = <String, Scene>{
  '12-uyeler': (tester, size) =>
      _open(tester, size, AppRoutes.members(homeServer)),
  '12-uyeler-secili': (tester, size) => _selected(tester, size, operatorName),
  '12-uyeler-secili-izleyici': (tester, size) =>
      _selected(tester, size, viewerName),
  '12-uyeler-yonetici': (tester, size) =>
      _selected(tester, size, operatorName, userId: adminId),
  '12-uyeler-onay-cikar': (tester, size) async {
    final app = await _selected(tester, size, operatorName);
    await app.tap(Strings.removeMember);
    return app;
  },
  '12-uyeler-onay-rol': (tester, size) async {
    final app = await _selected(tester, size, operatorName);
    await app.tapChip(Strings.roleViewer);
    return app;
  },
  '12-uyeler-onay-rol-yonetici': (tester, size) async {
    final app = await _selected(tester, size, adminName);
    await app.tapChip(Strings.roleViewer);
    return app;
  },
  '12-uyeler-yukleniyor': (tester, size) =>
      _openWith(tester, size, _loading(), AppRoutes.members('s1')),
  '12-uyeler-hata': (tester, size) =>
      _openWith(tester, size, _offline(), AppRoutes.members('s1')),

  '13-izinler': _permissions,
  '13-izinler-degisti': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.toggle('minecraft', Strings.actionRestart);
    return app;
  },
  '13-izinler-onay-sil': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.toggle('minecraft', Strings.actionRestart);
    await app.back();
    return app;
  },
  '13-izinler-bos': (tester, size) => _openWith(
    tester,
    size,
    ServerHttp(servers: [serverJson('s1')], members: [memberJson('m1')]),
    AppRoutes.servicePermissions('s1', 'm1'),
  ),
  '13-izinler-yukleniyor': (tester, size) => _openWith(
    tester,
    size,
    _loading(),
    AppRoutes.servicePermissions('s1', 'm1'),
  ),
  '13-izinler-hata': (tester, size) => _openWith(
    tester,
    size,
    _offline(),
    AppRoutes.servicePermissions('s1', 'm1'),
  ),

  '14-davet': (tester, size) =>
      _open(tester, size, AppRoutes.createInvite(homeServer)),
  '14-davet-yonetici': (tester, size) =>
      _open(tester, size, AppRoutes.createInvite(homeServer), userId: adminId),
  '14-davet-sonuc': (tester, size) async {
    // Without other invites, as in docs/ekranlar.
    final app = await _open(tester, size, AppRoutes.createInvite(nasServer));
    await app.tapChip(Strings.roleOperator);
    await app.enter(Strings.maxUses, '3');
    await app.createInvite();
    return app;
  },
  '14-davet-hatali': (tester, size) async {
    final app = await _open(tester, size, AppRoutes.createInvite(homeServer));
    await app.enter(Strings.maxUses, '51');
    await app.createInvite();
    return app;
  },
  '14-davet-429': (tester, size) async {
    final app = await _openWith(
      tester,
      size,
      ServerHttp(servers: [serverJson('s1')])
        ..on['POST /servers/s1/invites'] = (_) => errorAnswer(
          429,
          'rate_limited',
          message: 'Çok fazla deneme yaptın. Biraz sonra yeniden dene.',
          headers: {'retry-after': '125'},
        ),
      AppRoutes.createInvite('s1'),
    );
    await app.createInvite();
    return app;
  },
  '14-davet-onay-iptal': (tester, size) async {
    final app = await _open(tester, size, AppRoutes.createInvite(homeServer));
    await app.tapTrash();
    return app;
  },
  '14-davet-yukleniyor': (tester, size) =>
      _openWith(tester, size, _loading(), AppRoutes.createInvite('s1')),
  '14-davet-hata': (tester, size) =>
      _openWith(tester, size, _offline(), AppRoutes.createInvite('s1')),

  '25-davete-katil': (tester, size) =>
      _open(tester, size, AppRoutes.acceptInvite),
  '25-davete-katil-onizleme': (tester, size) async {
    final app = await startAsStranger(tester, size: size);
    await app.openLink(inviteLink(FakeBackend.inviteCode));
    return app;
  },
  '25-davete-katil-zaten-uye': (tester, size) async {
    final app = await _open(tester, size, AppRoutes.home);
    await app.openLink(inviteLink(FakeBackend.inviteCode));
    return app;
  },
  '25-davete-katil-suresi-dolmus': (tester, size) async {
    final app = await _open(tester, size, AppRoutes.home);
    await app.openLink(inviteLink(FakeBackend.expiredInviteCode));
    return app;
  },
};

String inviteLink(String code) => 'https://serverhelm.invalid/davet/$code';

/// Starts as a verified user who is not a member of [homeServer].
Future<TestApp> startAsStranger(WidgetTester tester, {Size? size}) async {
  final app = await _open(
    tester,
    size ?? tester.view.physicalSize,
    AppRoutes.settings,
    userId: viewerId,
  );
  app.backend!.members[homeServer]!.removeWhere(
    (member) => member['user_id'] == viewerId,
  );
  return app;
}

/// Takes the texts that the app hands to the share sheet.
List<String> installShareSheet(WidgetTester tester, {bool opens = true}) {
  final texts = <String>[];
  const channel = MethodChannel('serverhelm/share');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    texts.add(call.arguments as String);
    return opens;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return texts;
}

/// Follows what the app copies.
List<String> watchClipboard(WidgetTester tester) {
  final texts = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      texts.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return texts;
}

extension SharingSteps on TestApp {
  bool chipIsSelected(String label) =>
      tester.widget<AppFilterChip>(chip(label)).selected;

  Finder chip(String label) => find.widgetWithText(AppFilterChip, label);

  /// The labels of the role chips, in order.
  List<String> get chips => [
    for (final chip in tester.widgetList<AppFilterChip>(
      find.byType(AppFilterChip),
    ))
      chip.label,
  ];

  String get selectedChip => tester
      .widgetList<AppFilterChip>(find.byType(AppFilterChip))
      .singleWhere((chip) => chip.selected)
      .label;

  Future<void> tapChip(String label) => _tap(chip(label));

  /// The label is also the one of a card.
  Future<void> createInvite() =>
      _tap(find.widgetWithText(AppButton, Strings.createInvite));

  Future<void> tapTrash([int index = 0]) => _tap(
    find
        .byWidgetPredicate(
          (widget) =>
              widget is AppIconButton && widget.label == Strings.revokeInvite,
        )
        .at(index),
  );

  Finder permission(String service, String label) => find.descendant(
    of: find
        .ancestor(
          of: find.widgetWithText(SectionHeader, service),
          matching: find.byType(Column),
        )
        .first,
    matching: find.widgetWithText(PermissionRow, label),
  );

  bool isAllowed(String service, String label) =>
      tester.widget<PermissionRow>(permission(service, label)).value;

  Future<void> toggle(String service, String label) async {
    // Sections further down are built when they come near.
    await tester.scrollUntilVisible(
      find.widgetWithText(SectionHeader, service),
      100,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
          )
          .hitTestable()
          .first,
    );
    await _tap(permission(service, label));
  }

  AppButton button(String label) =>
      tester.widget(find.widgetWithText(AppButton, label));

  Future<void> _tap(Finder target) async {
    await tester.pumpAndSettle();
    // In the middle: the bars cover the edges.
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await settle();
  }
}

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

Future<TestApp> _selected(
  WidgetTester tester,
  Size size,
  String name, {
  String userId = ownerId,
}) async {
  final app = await _open(
    tester,
    size,
    AppRoutes.members(homeServer),
    userId: userId,
  );
  await app.tap(name);
  return app;
}

Future<TestApp> _permissions(WidgetTester tester, Size size) =>
    _open(tester, size, AppRoutes.servicePermissions(homeServer, operatorId));

const _calls = [
  'GET /servers/s1',
  'GET /servers/s1/members',
  'GET /servers/s1/members/m1/service-permissions',
  'GET /servers/s1/invites',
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
