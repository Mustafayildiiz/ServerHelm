import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/router.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/screens/debug/component_gallery_screen.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/fake_api.dart';
import '../support/test_app.dart';

/// The table of docs/05: number, route and title. Screen 20 has no token here.
final _screens = <(int, String, String)>[
  (1, AppRoutes.login, Strings.appName),
  (2, AppRoutes.register, Strings.titleRegister),
  (3, AppRoutes.home, Strings.navHome),
  (4, AppRoutes.servers, Strings.navServers),
  (5, AppRoutes.addServer, Strings.titleAddServer),
  (5, AppRoutes.pairServer(homeServer), Strings.titlePairServer),
  (6, AppRoutes.server(homeServer), 'Ev Sunucusu'),
  (7, AppRoutes.metrics(homeServer), Strings.titleMetrics),
  (8, AppRoutes.services(homeServer), Strings.titleServices),
  (9, AppRoutes.service(minecraft), 'minecraft'),
  (10, AppRoutes.alertRules, Strings.titleAlertRules),
  (11, AppRoutes.alerts, Strings.navAlerts),
  (12, AppRoutes.members(homeServer), Strings.titleMembers),
  (
    13,
    AppRoutes.memberPermissions(homeServer, operatorId),
    Strings.titleMemberPermissions,
  ),
  (14, AppRoutes.createInvite(homeServer), Strings.titleCreateInvite),
  (15, AppRoutes.reports(homeServer), Strings.titleReports),
  (16, AppRoutes.audit(homeServer), Strings.titleAudit),
  (17, AppRoutes.settings, Strings.navSettings),
  (18, AppRoutes.forgotPassword, Strings.titleForgotPassword),
  (19, AppRoutes.forgotPasswordSent, Strings.titleForgotPasswordSent),
  (20, AppRoutes.resetPassword, Strings.titleResetLinkInvalid),
  (21, AppRoutes.resetPasswordDone, Strings.titleResetPasswordDone),
  (22, AppRoutes.verifyEmail, Strings.titleVerifyEmail),
  (23, AppRoutes.verifyEmailDone, Strings.titleVerifyEmailDone),
  (24, AppRoutes.alert(cpuAlert), Strings.titleAlert),
  (25, AppRoutes.acceptInvite, Strings.titleAcceptInvite),
  (26, AppRoutes.console(homeServer), Strings.titleConsole),
  (27, AppRoutes.welcome, 'Sunucuların cebinde'),
  (28, AppRoutes.help, Strings.titleHelp),
  (29, AppRoutes.about, Strings.titleAbout),
  (30, AppRoutes.privacy, Strings.titlePrivacy),
  (30, AppRoutes.terms, Strings.titleTerms),
  (32, AppRoutes.homeSettings, Strings.titleHomeSettings),
  (33, AppRoutes.pinnedServices(homeServer), Strings.pinnedServices),
  (34, AppRoutes.serverOrder, Strings.titleServerOrder),
  (35, AppRoutes.terminalSettings, Strings.titleTerminal),
];

/// Screens without navigation (docs/05).
const _identity = {1, 2, 18, 19, 20, 21, 22, 23, 27, 28, 29, 30};

/// Screens that arrange the app. They have no navigation either.
const _arranging = {32, 33, 34, 35};

void main() {
  test('the table holds every screen but the terminal', () {
    expect({
      for (final (number, _, _) in _screens) number,
    }, {for (var i = 1; i <= 35; i++) i}..remove(31));
  });

  for (final (number, route, title) in _screens) {
    testWidgets('screen $number opens at $route', (tester) async {
      final app = await TestApp.start(
        tester,
        session: switch (number) {
          1 || 2 => TestSession.signedOut,
          22 => TestSession.unverified,
          _ => TestSession.verified,
        },
      );
      await app.go(route);

      expect(app.path, route);
      expect(
        find.descendant(of: find.byType(AppPage), matching: find.text(title)),
        findsWidgets,
      );
      expect(
        find.byType(GlassTabBar),
        // The console has its command line there, the permissions their save bar.
        _identity.contains(number) ||
                _arranging.contains(number) ||
                number == 13 ||
                number == 26
            ? findsNothing
            : findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  group('start', () {
    for (final (session, path) in [
      (TestSession.signedOut, AppRoutes.login),
      (TestSession.unverified, AppRoutes.verifyEmail),
      (TestSession.verified, AppRoutes.home),
    ]) {
      testWidgets('${session.name} leads to $path', (tester) async {
        final app = await TestApp.start(tester, session: session);
        expect(app.path, path);
      });
    }
  });

  group('redirect', () {
    const signedOut = SignedOut();
    final unverified = SignedIn(id: 1, user: testUser(verified: false));
    final verified = SignedIn(id: 1, user: testUser());

    test('follows the session on every route', () {
      const always = {
        AppRoutes.forgotPassword,
        AppRoutes.forgotPasswordSent,
        AppRoutes.resetPassword,
        AppRoutes.resetPasswordDone,
        ...AppRoutes.information,
      };
      const entrance = {AppRoutes.login, AppRoutes.register};
      final paths = [
        AppRoutes.start,
        for (final (_, route, _) in _screens) route,
      ];
      for (final hasInvite in [false, true]) {
        for (final path in paths) {
          String? from(SessionState session) =>
              redirectFor(session, path: path, hasInvite: hasInvite);

          if (always.contains(path)) {
            expect(from(signedOut), isNull, reason: path);
            expect(from(unverified), isNull, reason: path);
            expect(from(verified), isNull, reason: path);
            continue;
          }
          expect(
            from(signedOut),
            entrance.contains(path) ? isNull : AppRoutes.login,
            reason: path,
          );
          expect(
            from(unverified),
            path == AppRoutes.verifyEmail ? isNull : AppRoutes.verifyEmail,
            reason: path,
          );
          expect(from(verified), switch (path) {
            AppRoutes.start || AppRoutes.login || AppRoutes.register =>
              hasInvite ? AppRoutes.acceptInvite : AppRoutes.home,
            AppRoutes.verifyEmail => AppRoutes.verifyEmailDone,
            _ => null,
          }, reason: path);
        }
      }
    });

    testWidgets('leads through registration', (tester) async {
      final app = await TestApp.start(tester);
      await app.push(AppRoutes.register);
      await app.signIn(verified: false);
      expect(app.path, AppRoutes.verifyEmail);

      await app.signIn();
      expect(app.path, AppRoutes.verifyEmailDone);
      await tester.tap(find.text(Strings.continueAction));
      await app.settle();
      expect(app.path, AppRoutes.home);
    });

    testWidgets('ends at the login when the session ends', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.server(homeServer));
      await app.push(AppRoutes.service(minecraft));
      await app.signOut(SessionEndReason.expired);

      expect(app.path, AppRoutes.login);
      expect(find.byType(GlassTabBar), findsNothing);
      expect(await app.back(), isFalse);
    });

    testWidgets('leaves nothing of the last user behind', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.server(homeServer));
      await app.signOut();
      await app.signIn(id: adminId);
      expect(app.path, AppRoutes.home);

      await app.openTab(AppDestination.servers);
      expect(app.path, AppRoutes.servers);
    });

    testWidgets('sends a user without verified address to the code', (
      tester,
    ) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.signIn(verified: false);
      expect(app.path, AppRoutes.verifyEmail);
    });
  });

  group('navigation', () {
    testWidgets('destinations keep their pages', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.metrics(homeServer));
      await app.openTab(AppDestination.settings);
      expect(app.path, AppRoutes.settings);
      await app.openTab(AppDestination.servers);
      expect(app.path, AppRoutes.metrics(homeServer));
      await app.openTab(AppDestination.servers);
      expect(app.path, AppRoutes.servers);
    });

    testWidgets('back leads through the parents', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.memberPermissions(homeServer, operatorId));
      final paths = <String>[];
      while (await app.back()) {
        paths.add(app.path);
      }
      expect(paths, [
        AppRoutes.members(homeServer),
        AppRoutes.server(homeServer),
        AppRoutes.servers,
      ]);
    });

    testWidgets('back returns from another destination', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.alert(cpuAlert));
      await app.push(AppRoutes.server(homeServer));
      expect(app.path, AppRoutes.server(homeServer));
      await app.push(AppRoutes.service(minecraft));
      expect(app.path, AppRoutes.service(minecraft));

      await tester.tap(find.bySemanticsLabel(Strings.back).last);
      await app.settle();
      expect(app.path, AppRoutes.server(homeServer));
      await app.back();
      expect(app.path, AppRoutes.alert(cpuAlert));
      await app.back();
      expect(app.path, AppRoutes.alerts);
    });

    testWidgets('the back button works on a first page', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.service(minecraft));
      await tester.tap(find.bySemanticsLabel(Strings.back).last);
      await app.settle();
      expect(app.path, AppRoutes.services(homeServer));
    });

    testWidgets('an unknown route leads to the start', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go('/unknown/route');
      expect(app.path, AppRoutes.home);
    });

    testWidgets('pages have the transition of Material', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.server(homeServer));
      final route = ModalRoute.of(tester.element(find.byType(AppPage)));
      expect(route, isA<MaterialRouteTransitionMixin<Object?>>());
    });

    testWidgets('the gallery opens in a debug build without a session', (
      tester,
    ) async {
      final app = await TestApp.start(tester);
      await tester.longPress(find.byType(IconTile));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(app.path, ComponentGalleryScreen.route);
      expect(find.byType(ComponentGalleryScreen), findsOneWidget);
    });
  });
}
