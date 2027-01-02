import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/app.dart';
import '../support/auth_scenes.dart';
import '../support/auth_steps.dart';
import '../support/console_scenes.dart';
import '../support/customization_scenes.dart';
import '../support/fake_api.dart';
import '../support/history_scenes.dart';
import '../support/layout_checks.dart';
import '../support/info_scenes.dart';
import '../support/server_scenes.dart';
import '../support/service_scenes.dart';
import '../support/settings_scenes.dart';
import '../support/sharing_scenes.dart';
import '../support/terminal_scenes.dart';
import '../support/test_app.dart';

void main() {
  const smallPortrait = Size(360, 640);
  const smallLandscape = Size(640, 360);

  for (final MapEntry(key: name, value: scene) in {
    ...authScenes,
    ...infoScenes,
    ...serverScenes,
    ...serviceScenes,
    ...consoleScenes,
    ...terminalScenes,
    ...settingsScenes,
    ...customizationScenes,
    ...sharingScenes,
    ...alertScenes,
    ...historyScenes,
  }.entries) {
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
          for (final scale in [1.0, 1.3, 2.0]) {
            setScreen(tester, size);
            platform.textScaleFactorTestValue = scale;
            await tester.pumpAndSettle();
            // An overflow fails the test by itself.
            // The address of a member stays on one line, as in docs/ekranlar.
            expectNoCutText(tester, except: [MemberDetail]);
            await expectAccessibleTargets(tester);
          }
        }
      }, timeout: const Timeout(Duration(minutes: 1)));
    }
  }

  group('with the keyboard', () {
    /// Opens the keyboard and checks that [field] and then [button], if any, can be
    /// used.
    Future<void> check(
      WidgetTester tester,
      Size size,
      Finder Function() field,
      String? button,
    ) async {
      final height = size.width > size.height ? 200.0 : 300.0;
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        await tester.showKeyboard(field());
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pumpAndSettle();

        final visible = Offset.zero & Size(size.width, size.height - height);
        final box = tester.getRect(field());
        expect(visible.contains(box.topLeft), isTrue, reason: '$box');
        expect(visible.contains(box.bottomRight), isTrue, reason: '$box');
        expect(field().hitTestable(), findsOneWidget);

        if (button != null) {
          final target = find.widgetWithText(AppButton, button).last;
          // In the middle: the top bar covers the edge.
          await Scrollable.ensureVisible(
            tester.element(target),
            alignment: 0.5,
          );
          await tester.pumpAndSettle();
          final reached = tester.getRect(target);
          expect(visible.contains(reached.center), isTrue, reason: '$reached');
          expect(target.hitTestable(), findsOneWidget);
        }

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

      testWidgets('also on the server screens, $name', (tester) async {
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final app = await TestApp.start(
          tester,
          size: size,
          session: TestSession.verified,
        );
        await app.go(AppRoutes.servers);
        await check(
          tester,
          size,
          () => find.descendant(
            of: find.byType(AppSearchBar),
            matching: find.byType(TextField),
          ),
          null,
        );
        for (final list in [
          AppRoutes.services(homeServer),
          AppRoutes.audit(homeServer),
        ]) {
          await app.go(list);
          await check(tester, size, () => find.byType(TextField), null);
        }
        await app.go(AppRoutes.console(homeServer));
        await check(tester, size, () => app.consoleInput, null);
        await app.go(AppRoutes.servers);
        await app.push(AppRoutes.addServer);
        await check(
          tester,
          size,
          () => app.field(Strings.serverDescription),
          Strings.continueAction,
        );
        await app.enter(Strings.serverName, 'Depo');
        await app.tap(Strings.continueAction);
        await check(
          tester,
          size,
          () => app.field(Strings.pairingCode),
          Strings.pair,
        );

        await app.go(AppRoutes.createInvite(homeServer));
        await check(
          tester,
          size,
          () => app.field(Strings.maxUses),
          Strings.createInvite,
        );
        await app.go(AppRoutes.acceptInvite);
        await check(
          tester,
          size,
          () => app.field(Strings.inviteCode),
          Strings.continueAction,
        );

        await app.go(AppRoutes.server(homeServer));
        await app.tap(Strings.editServer);
        for (final button in [Strings.save, Strings.deleteServer]) {
          await check(
            tester,
            size,
            () => app.field(Strings.serverDescription),
            button,
          );
        }
        await app.back();

        await app.tap(Strings.deleteServer);
        await check(
          tester,
          size,
          () => app.field(Strings.serverName),
          Strings.delete,
        );
      });

      testWidgets('also in the sheets of rules and settings, $name', (
        tester,
      ) async {
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final app = await TestApp.start(
          tester,
          size: size,
          session: TestSession.verified,
        );
        await app.go(AppRoutes.alertRules);
        await app.addRule();
        for (final label in [Strings.ruleThreshold('%'), Strings.ruleMinutes]) {
          await check(tester, size, () => app.field(label), Strings.save);
        }
        await app.back();

        await app.go(AppRoutes.settings);
        await app.tapCentered(find.text(Strings.editProfile));
        await check(
          tester,
          size,
          () => app.field(Strings.displayName),
          Strings.save,
        );
        await app.back();

        await app.tapCentered(find.text(Strings.changePassword));
        for (final label in [
          Strings.currentPassword,
          Strings.newPassword,
          Strings.confirmNewPassword,
        ]) {
          await check(
            tester,
            size,
            () => app.field(label),
            Strings.updatePassword,
          );
        }
        await app.back();

        await app.tapCentered(find.text(Strings.deleteAccount));
        await check(
          tester,
          size,
          () => app.field(Strings.password),
          Strings.deleteAccount,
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
