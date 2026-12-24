import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_scenes.dart';
import '../support/auth_steps.dart';
import '../support/layout_checks.dart';
import '../support/test_app.dart';

void main() {
  const smallPortrait = Size(360, 640);
  const smallLandscape = Size(640, 360);

  for (final MapEntry(key: name, value: scene) in authScenes.entries) {
    for (final brightness in Brightness.values) {
      testWidgets('$name fits, ${brightness.name}', (tester) async {
        final platform = tester.platformDispatcher;
        platform.platformBrightnessTestValue = brightness;
        addTearDown(platform.clearAllTestValues);
        await scene(tester, portrait);

        for (final size in [
          portrait,
          landscape,
          smallPortrait,
          smallLandscape,
        ]) {
          for (final scale in [1.0, 2.0]) {
            setScreen(tester, size);
            platform.textScaleFactorTestValue = scale;
            await tester.pumpAndSettle();
            // An overflow fails the test by itself.
            expectNoCutText(tester);
            await expectAccessibleTargets(tester);
          }
        }
      });
    }
  }

  group('with the keyboard', () {
    /// Opens the keyboard and checks that [field] and then [button] can be used.
    Future<void> check(
      WidgetTester tester,
      Size size,
      Finder Function() field,
      String button,
    ) async {
      final height = size.width > size.height ? 200.0 : 300.0;
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        await tester.showKeyboard(field());
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pumpAndSettle();

        final visible = Offset.zero & Size(size.width, size.height - height);
        final box = tester.getRect(field());
        expect(visible.contains(box.topLeft), isTrue, reason: '$box');
        expect(visible.contains(box.bottomRight), isTrue, reason: '$box');

        final target = find.widgetWithText(AppButton, button).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        final reached = tester.getRect(target);
        expect(visible.contains(reached.center), isTrue, reason: '$reached');
        expect(target.hitTestable(), findsOneWidget);

        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();
      }
    }

    for (final (size, name) in [
      (portrait, 'portrait'),
      (smallPortrait, 'small portrait'),
      (landscape, 'landscape'),
      (smallLandscape, 'small landscape'),
    ]) {
      testWidgets('fields and buttons stay in reach, $name', (tester) async {
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final app = await TestApp.start(tester, size: size);
        await check(
          tester,
          size,
          () => app.field(Strings.password),
          Strings.login,
        );

        await app.tap(Strings.forgotPassword);
        await check(
          tester,
          size,
          () => app.field(Strings.email),
          Strings.sendLink,
        );
        await app.tap(Strings.backToLogin);

        await app.tap(Strings.toRegister);
        await check(
          tester,
          size,
          () => app.field(Strings.password),
          Strings.register,
        );
        await app.register();
        await check(tester, size, () => app.codeInput, Strings.verify);

        await tester.pump(const Duration(seconds: 60));
        await app.tap(Strings.changeEmail);
        await check(tester, size, () => app.field(Strings.email), Strings.save);
        await app.back();

        await app.openLink(resetLink);
        await check(
          tester,
          size,
          () => app.field(Strings.confirmPassword),
          Strings.updatePassword,
        );
      });
    }
  });

  testWidgets('a landscape heading keeps clear of the back button', (
    tester,
  ) async {
    final app = await TestApp.start(tester, size: smallLandscape);
    await app.push('/forgot-password/sent');
    final back = tester.getRect(find.bySemanticsLabel(Strings.back));
    final tile = tester.getRect(find.byType(IconTile));
    expect(back.overlaps(tile), isFalse);
  });
}
