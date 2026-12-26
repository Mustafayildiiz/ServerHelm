// Writes the frames of the sliding choices to PNG files, to look at a movement slowly.
//
//   flutter test tool/motion.dart
//
// Output: build/screenshots/hareket-*. The number in the name is the time in ms.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';

import '../test/support/fonts.dart';
import '../test/support/test_app.dart';
import 'save_screenshot.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> film(WidgetTester tester, String name, Finder target) async {
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.4);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pump();
    await tester.pump();
    for (var time = 0; time <= 360; time += 40) {
      await saveScreenshot(
        tester,
        'hareket-$name-${'$time'.padLeft(3, '0')}',
        settled: false,
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  testWidgets('settings', (tester) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(AppRoutes.settings);
    await film(tester, 'tema', find.text(Strings.themeLight));
    await film(tester, 'renk', find.bySemanticsLabel(Strings.accentPurple));
    await app.settle();
  });

  testWidgets('filters', (tester) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(AppRoutes.alerts);
    await film(tester, 'filtre', find.text(Strings.filterAcknowledged));
    await film(tester, 'uyari', find.textContaining(Strings.notifications));
    await app.settle();
  });
}
