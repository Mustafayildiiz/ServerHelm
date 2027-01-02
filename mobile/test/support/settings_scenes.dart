import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/providers/app_providers.dart';

import 'alert_scenes.dart';
import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'fake_push.dart';
import 'fake_releases.dart';
import 'server_http.dart';
import 'sharing_scenes.dart';
import 'test_app.dart';

/// Screen 17 with every main colour, and its sheets. A name starts with the number in docs/17.
final settingsScenes = <String, Scene>{
  '17-ayarlar': _open,
  for (final accent in AppAccent.values.skip(1))
    '17-ayarlar-${accent.name}': (tester, size) =>
        _open(tester, size, {'appearance.accent': accent.name}),
  '17-ayarlar-alt': (tester, size) async {
    final app = await _open(tester, size);
    await Scrollable.ensureVisible(
      tester.element(find.text(Strings.version(appVersion))),
      alignment: 1,
    );
    await tester.pumpAndSettle();
    final controller = Scrollable.of(
      tester.element(find.text(Strings.version(appVersion))),
    ).position;
    controller.jumpTo(controller.maxScrollExtent);
    await tester.pumpAndSettle();
    return app;
  },
  '17-ayarlar-yeni-surum': (tester, size) async {
    final app = await _open(tester, size, newVersion);
    await Scrollable.ensureVisible(
      tester.element(find.text(Strings.newVersionSetting('1.10.0'))),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    return app;
  },
  '17-ayarlar-izin-kapali': (tester, size) async {
    final app = await TestApp.start(
      tester,
      size: size,
      session: TestSession.verified,
      push: FakePush(),
      permission: FakePermission(allowed: false, grants: false),
    );
    await app.go(AppRoutes.settings);
    await Scrollable.ensureVisible(
      tester.element(find.text(Strings.notificationsOff)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    return app;
  },
  '17-ayarlar-tercihler-hata': (tester, size) async {
    final app = await openWith(
      tester,
      size,
      ServerHttp()..on['GET /me/notification-preferences'] = noConnection,
      AppRoutes.settings,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text(Strings.preferencesFailed)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    return app;
  },
  '17-ayarlar-profil': _sheet(Strings.editProfile),
  '17-ayarlar-parola': _sheet(Strings.changePassword),
  '17-ayarlar-parola-hatali': (tester, size) async {
    final app = await _sheet(Strings.changePassword)(tester, size);
    // Too short, which the fake API takes for a wrong one.
    await app.changePassword(current: 'yanlis', fresh: testPassword);
    return app;
  },
  '17-ayarlar-tercihler': _sheet(Strings.notificationPreferences),
  '17-ayarlar-tercihler-sunucu': (tester, size) async {
    final app = await _sheet(Strings.notificationPreferences)(tester, size);
    await app.tapChip('Atölye NAS');
    return app;
  },
  '17-ayarlar-tercihler-sessiz': (tester, size) async {
    final app = await _sheet(Strings.notificationPreferences)(tester, size);
    await app.tapToggle(Strings.quietHours);
    await Scrollable.ensureVisible(
      tester.element(find.text(Strings.quietEnd)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    return app;
  },
  '17-ayarlar-saat': (tester, size) async {
    final app = await _sheet(Strings.notificationPreferences)(tester, size);
    await app.tapToggle(Strings.quietHours);
    await app.tapCentered(find.text(Strings.quietStart));
    return app;
  },
  '17-ayarlar-hesap-sil': _sheet(Strings.deleteAccount),
  '17-ayarlar-hesap-sil-hatali': (tester, size) async {
    final app = await _sheet(Strings.deleteAccount)(tester, size);
    await app.deleteAccount('yanlis');
    return app;
  },
  '17-ayarlar-hesap-sil-sunucu': (tester, size) async {
    final app = await _sheet(Strings.deleteAccount)(tester, size);
    await app.deleteAccount(testPassword);
    return app;
  },
  '17-ayarlar-onay-cikis': _sheet(Strings.signOut),
};

/// Taps [label] on the screen.
Scene _sheet(String label) => (tester, size) async {
  final app = await _open(tester, size);
  await app.tapCentered(find.text(label));
  return app;
};

extension SettingsSteps on TestApp {
  /// Fills in the sheet "Parolayı değiştir" and sends it.
  Future<void> changePassword({
    required String current,
    required String fresh,
  }) async {
    await enter(Strings.currentPassword, current);
    await enter(Strings.newPassword, fresh);
    await enter(Strings.confirmNewPassword, fresh);
    await tapButton(Strings.updatePassword);
  }

  /// Fills in the sheet "Hesabı sil" and sends it.
  Future<void> deleteAccount(String password) async {
    await enter(Strings.password, password);
    await tapButton(Strings.deleteAccount);
  }
}

Future<TestApp> _open(
  WidgetTester tester,
  Size size, [
  Map<String, Object> preferences = const {},
]) async {
  final app = await TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    preferences: preferences,
  );
  // The name and address of the sample user. Not awaited: the answer comes with a timer,
  // which only runs while the tester pumps.
  unawaited(app.container.read(authServiceProvider).syncUser());
  await app.settle();
  await app.go(AppRoutes.settings);
  return app;
}
