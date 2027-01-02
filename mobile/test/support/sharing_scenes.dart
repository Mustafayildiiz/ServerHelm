import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/models/models.dart';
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
  '12-uyeler-yonetici': (tester, size) =>
      _open(tester, size, AppRoutes.members(homeServer), userId: adminId),
  '12-uyeler-kendisi': (tester, size) async {
    final app = await _open(tester, size, AppRoutes.members(homeServer));
    await app.tap(Strings.self(ownerName));
    return app;
  },
  '12-uyeler-yukleniyor': (tester, size) =>
      _openWith(tester, size, _loading(), AppRoutes.members('s1')),
  '12-uyeler-hata': (tester, size) =>
      _openWith(tester, size, _offline(), AppRoutes.members('s1')),

  '13-yetkiler': _permissions,
  '13-yetkiler-alt': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.show(find.text(Strings.removeMember));
    return app;
  },
  '13-yetkiler-on-ayar': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.pick(Strings.roleAdmin);
    return app;
  },
  '13-yetkiler-degisti': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.flip(Strings.manageRules);
    return app;
  },
  '13-yetkiler-servis': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.openScope(Strings.actionStop);
    return app;
  },
  '13-yetkiler-servis-tumu': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.openScope(Strings.actionStop);
    await app.pick(Strings.scopeAll);
    return app;
  },
  '13-yetkiler-servis-yok': (tester, size) async {
    final app = await _openWith(
      tester,
      size,
      ServerHttp(permissions: permissionsJson(memberJson('m1'), services: [])),
      AppRoutes.memberPermissions('s1', 'm1'),
    );
    await app.openScope(Strings.actionStop);
    await app.pick(Strings.scopeSome);
    return app;
  },
  '13-yetkiler-terminal': (tester, size) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      size: size,
    );
    await app.go(AppRoutes.memberPermissions(homeServer, adminId));
    await app.flip(Strings.titleTerminal);
    return app;
  },
  '13-yetkiler-sinirli': (tester, size) => _restricted(tester, size),
  '13-yetkiler-sinirli-alt': (tester, size) async {
    final app = await _restricted(tester, size);
    await app.show(find.text(Strings.removeMember));
    return app;
  },
  '13-yetkiler-sinirli-servis': (tester, size) async {
    final app = await _restricted(tester, size);
    await app.openScope(Strings.actionStop);
    return app;
  },
  '13-yetkiler-429': (tester, size) async {
    final app = await _openWith(
      tester,
      size,
      ServerHttp(permissions: permissionsJson(memberJson('m1')))
        ..on['PUT /servers/s1/members/m1/permissions'] = (_) => errorAnswer(
          429,
          'rate_limited',
          message: 'Çok fazla deneme yaptın. Biraz sonra yeniden dene.',
          headers: {'retry-after': '125'},
        ),
      AppRoutes.memberPermissions('s1', 'm1'),
    );
    await app.flip(Strings.manageRules);
    await app.tap(Strings.save);
    return app;
  },
  '13-yetkiler-onay-cikis': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.flip(Strings.manageRules);
    await app.back();
    return app;
  },
  '13-yetkiler-onay-cikar': (tester, size) async {
    final app = await _permissions(tester, size);
    await app.press(Strings.removeMember);
    return app;
  },
  '13-yetkiler-yukleniyor': (tester, size) => _openWith(
    tester,
    size,
    _loading(),
    AppRoutes.memberPermissions('s1', 'm1'),
  ),
  '13-yetkiler-hata': (tester, size) => _openWith(
    tester,
    size,
    _offline(),
    AppRoutes.memberPermissions('s1', 'm1'),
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

  // Screen 13.

  Finder _toggle(String label) => find.widgetWithText(ToggleRow, label);

  bool isOn(String label) => tester.widget<ToggleRow>(_toggle(label)).value;

  /// Whether the switch of [label] can be moved.
  bool canFlip(String label) =>
      tester.widget<ToggleRow>(_toggle(label)).onChanged != null;

  Future<void> flip(String label) => _tap(_toggle(label));

  /// Opens the sheet with the services of a permission.
  Future<void> openScope(String label) =>
      _tap(find.widgetWithText(SettingRow, label));

  /// What the row says about the services, for example "2 servis".
  String? scopeOf(String label) =>
      tester.widget<SettingRow>(find.widgetWithText(SettingRow, label)).value;

  Finder option(String label) => find.descendant(
    of: find.byWidgetPredicate((widget) => widget is Segment),
    matching: find.text(label),
  );

  /// Chooses a part of the topmost segment.
  Future<void> pick(String label) => _tap(option(label).last);

  Future<void> press(String label) =>
      _tap(find.widgetWithText(AppButton, label));

  Future<void> show(Finder target) async {
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pumpAndSettle();
  }

  AppButton button(String label) =>
      tester.widget(find.widgetWithText(AppButton, label));

  Future<void> _tap(Finder target) async {
    // In the middle: the bars cover the edges.
    await show(target);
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

Future<TestApp> _permissions(WidgetTester tester, Size size) =>
    _open(tester, size, AppRoutes.memberPermissions(homeServer, operatorId));

/// The admin may not read the audit log and may stop two services only.
Future<TestApp> _restricted(WidgetTester tester, Size size) async {
  final app = await _open(tester, size, AppRoutes.home, userId: adminId);
  restrictAdmin(app.backend!);
  await app.go(AppRoutes.memberPermissions(homeServer, operatorId));
  return app;
}

void restrictAdmin(FakeBackend backend) {
  final member = backend.memberOf(homeServer, adminId)!;
  final stop = backend.memberPermissions.grants
      .firstWhere((grant) => grant.code == 'service.stop')
      .serviceIds;
  backend.grants[(homeServer, adminId)] = [
    for (final grant in backend.grantsOf(homeServer, member))
      switch (grant.code) {
        'service.stop' => PermissionGrant.services(grant.code, stop),
        'audit.read' => PermissionGrant.none(grant.code),
        _ => grant,
      },
  ];
}

const _calls = [
  'GET /servers/s1',
  'GET /servers/s1/members',
  'GET /servers/s1/members/m1/permissions',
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
