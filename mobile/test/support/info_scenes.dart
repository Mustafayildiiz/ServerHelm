import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';

import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'test_app.dart';

/// An address for tests.
const testSupport = 'destek@serverhelm.test';

/// Screens 27 to 30, and what leads to them. A name starts with the number in docs/17.
final infoScenes = <String, Scene>{
  '27-tanitim-1': _intro(0),
  '27-tanitim-2': _intro(1),
  '27-tanitim-3': _intro(2),
  '28-yardim': (tester, size) async {
    final app = await _open(AppRoutes.help)(tester, size);
    await app.tap(Strings.helpGuide.first.$1);
    return app;
  },
  '28-yardim-alt': _openAt(AppRoutes.help, Strings.supportNote),
  '29-hakkinda': _open(AppRoutes.about),
  '29-hakkinda-lisanslar': (tester, size) async {
    final app = await _open(AppRoutes.about)(tester, size);
    await app.tap(Strings.licenses);
    return app;
  },
  '30-gizlilik': _open(AppRoutes.privacy),
  '30-sartlar': _open(AppRoutes.terms),
  '02-kayit-alt': _openAt(AppRoutes.register, Strings.titlePrivacy),
  '17-ayarlar-bilgi': (tester, size) async {
    final app = await TestApp.start(
      tester,
      size: size,
      session: TestSession.verified,
    );
    await app.go(AppRoutes.settings);
    await _show(tester, Strings.titleAbout);
    return app;
  },
};

Scene _intro(int page) => (tester, size) async {
  final app = await TestApp.start(tester, size: size, intro: true);
  for (var i = 0; i < page; i++) {
    await app.tap(Strings.introNext);
  }
  return app;
};

Scene _open(String route) => (tester, size) async {
  final app = await TestApp.start(
    tester,
    size: size,
    supportEmail: testSupport,
  );
  app.router.push<void>(route).ignore();
  await app.settle();
  return app;
};

Scene _openAt(String route, String text) => (tester, size) async {
  final app = await _open(route)(tester, size);
  await _show(tester, text);
  return app;
};

Future<void> _show(WidgetTester tester, String text) async {
  await Scrollable.ensureVisible(
    tester.element(find.text(text).last),
    alignment: 0.9,
  );
  await tester.pumpAndSettle();
}
