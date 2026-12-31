import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_push.dart';
import '../support/info_scenes.dart';
import '../support/test_app.dart';

/// Screens 27 to 30.
void main() {
  /// What was opened in other apps.
  List<String> outside(WidgetTester tester, {bool opens = true}) {
    final opened = <String>[];
    const channel = MethodChannel('serverhelm/outside');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'androidVersion') return '15';
      opened.add(call.arguments as String);
      return opens;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return opened;
  }

  group('the introduction', () {
    testWidgets('is shown at the first start only', (tester) async {
      final app = await TestApp.start(tester, intro: true);
      expect(app.path, AppRoutes.welcome);
      await app.tap(Strings.introNext);
      await app.tap(Strings.introNext);
      expect(find.text(Strings.introSkip), findsNothing);
      await app.tap(Strings.introStart);
      expect(app.path, AppRoutes.login);

      await tester.pumpWidget(const SizedBox());
      final next = await TestApp.start(tester, preferences: null);
      expect(next.path, AppRoutes.login);
    });

    testWidgets('can be skipped', (tester) async {
      final app = await TestApp.start(tester, intro: true);
      await app.tap(Strings.introSkip);
      expect(app.path, AppRoutes.login);
    });

    testWidgets('is swiped, and goes back page by page', (tester) async {
      final app = await TestApp.start(tester, intro: true);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await app.settle();
      expect(find.text(Strings.introPages[1].$1), findsOneWidget);
      expect(await app.back(), isTrue);
      expect(find.text(Strings.introPages[0].$1), findsOneWidget);
      // The first page closes the app.
      expect(await app.back(), isFalse);
    });

    testWidgets('turns at once without animations', (tester) async {
      final app = await TestApp.start(
        tester,
        intro: true,
        preferences: {'appearance.motion': false},
      );
      await tester.tap(find.text(Strings.introNext));
      await tester.pump();
      await tester.pump();
      expect(find.text(Strings.introPages[1].$1), findsOneWidget);
      expect(find.text(Strings.introPages[0].$1), findsNothing);
      expect(app.path, AppRoutes.welcome);
    });

    testWidgets('is not in the way of a session or a link', (tester) async {
      for (final (session, link, path) in [
        (TestSession.verified, '/', AppRoutes.home),
        (TestSession.unverified, '/', AppRoutes.verifyEmail),
        (TestSession.signedOut, resetLink, AppRoutes.resetPassword),
        (
          TestSession.signedOut,
          'https://serverhelm.invalid/davet/K7F2-9QXM',
          AppRoutes.login,
        ),
      ]) {
        await tester.pumpWidget(const SizedBox());
        final app = await TestApp.start(
          tester,
          intro: true,
          session: session,
          link: link,
        );
        expect(app.path, path);
      }
    });

    testWidgets('returns to the help that opened it', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.push(AppRoutes.help);
      await app.tap(Strings.introAgain);
      expect(app.path, AppRoutes.welcome);
      await app.tap(Strings.introSkip);
      expect(app.path, AppRoutes.help);
    });
  });

  group('the help', () {
    testWidgets('shows one answer at a time', (tester) async {
      final app = await TestApp.start(tester);
      await app.push(AppRoutes.help);
      final first = find.textContaining(
        'serverhelm-agent pair',
        findRichText: true,
      );
      final second = find.textContaining(
        'serverhelm-agent list',
        findRichText: true,
      );
      expect(first, findsNothing);
      await app.tap(Strings.helpGuide[0].$1);
      expect(first, findsOneWidget);
      await app.tap(Strings.helpGuide[1].$1);
      expect(first, findsNothing);
      expect(second, findsOneWidget);
      await app.tap(Strings.helpGuide[1].$1);
      expect(second, findsNothing);
    });

    testWidgets('starts a mail that names only the versions', (tester) async {
      final opened = outside(tester);
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        supportEmail: testSupport,
      );
      await app.push(AppRoutes.help);
      await app.tap(Strings.sendEmail);
      final mail = Uri.parse(opened.single);
      expect((mail.scheme, mail.path), ('mailto', testSupport));
      expect(mail.queryParameters, {
        'subject': 'ServerHelm destek',
        'body': '\n\n\nServerHelm $appVersion\nAndroid 15',
      });
      for (final secret in [
        ownerId,
        ownerEmail,
        'Ev Sunucusu',
        'test-access',
      ]) {
        expect(Uri.decodeFull(opened.single), isNot(contains(secret)));
      }
    });

    testWidgets('has no mail row without an address', (tester) async {
      final app = await TestApp.start(tester);
      await app.push(AppRoutes.help);
      expect(find.text(Strings.sendEmail), findsNothing);
      expect(find.text(Strings.reportBug), findsOneWidget);
    });

    testWidgets('names the address that did not open', (tester) async {
      final opened = outside(tester, opens: false);
      final app = await TestApp.start(tester, supportEmail: testSupport);
      await app.push(AppRoutes.help);
      await app.tap(Strings.reportBug);
      expect(find.text(Strings.openFailed(issuesAddress)), findsOneWidget);
      await app.tap(Strings.sendEmail);
      expect(find.text(Strings.openFailed(testSupport)), findsOneWidget);
      expect(opened, hasLength(2));
    });

    testWidgets('makes way for the alert of a push', (tester) async {
      final push = FakePush();
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        push: push,
      );
      await app.go(AppRoutes.settings);
      await app.tapCentered(find.text(Strings.titleHelp));
      expect(app.path, AppRoutes.help);
      await app.tap(Strings.introAgain);
      push.open(cpuPush);
      await app.settle();
      expect(tester.takeException(), isNull);
      expect(app.path, AppRoutes.alert(cpuAlert));
      await app.back();
      expect(tester.takeException(), isNull);
      expect(app.path, AppRoutes.settings);
    });

    testWidgets('makes way for an invite', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.settings);
      await app.tapCentered(find.text(Strings.titleHelp));
      await app.openLink('https://serverhelm.invalid/davet/K7F2-9QXM');
      expect(tester.takeException(), isNull);
      expect(app.path, AppRoutes.acceptInvite);
    });

    testWidgets('closes with the session', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.settings);
      await app.tapCentered(find.text(Strings.titleHelp));
      await app.signOut();
      expect(tester.takeException(), isNull);
      expect(app.path, AppRoutes.login);
    });
  });

  testWidgets('the settings lead to the about page and its links', (
    tester,
  ) async {
    final opened = outside(tester);
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(AppRoutes.settings);
    await app.tapCentered(find.text(Strings.titleAbout));
    expect(find.text(Strings.aboutVersion(appVersion)), findsOneWidget);
    await app.tap(Strings.sourceCode);
    expect(opened, [repositoryAddress]);
    await app.tap(Strings.titleTerms);
    expect(app.path, AppRoutes.terms);
    await app.back();
    await app.back();
    expect(app.path, AppRoutes.settings);
  });

  group('the legal texts', () {
    test('are those of docs/19', () {
      final document = File('../docs/19-yasal-metinler.md').readAsStringSync();
      for (final (title, file) in [
        (Strings.titlePrivacy, 'privacy'),
        (Strings.titleTerms, 'terms'),
      ]) {
        final start = document.indexOf('\n## $title\n') + title.length + 5;
        final end = document.indexOf('\n## ', start);
        final text = document.substring(start, end < 0 ? null : end);
        expect(
          File('assets/legal/$file.txt').readAsStringSync().trim(),
          text.trim(),
        );
      }
    });

    testWidgets('name the support, which is one tap away', (tester) async {
      final opened = outside(tester);
      final app = await TestApp.start(tester, supportEmail: testSupport);
      await app.push(AppRoutes.privacy);
      expect(find.textContaining('{destek}', findRichText: true), findsNothing);
      final contact = find.textContaining(
        'İletişim: $testSupport',
        findRichText: true,
      );
      await tester.tapOnText(find.textRange.ofSubstring(testSupport).first);
      await app.settle();
      expect(contact, findsOneWidget);
      expect(opened.single, startsWith('mailto:$testSupport?'));
    });

    testWidgets('keep what was typed into the registration', (tester) async {
      final app = await TestApp.start(tester);
      await app.tap(Strings.toRegister);
      await app.enter(Strings.displayName, 'Derya Aksoy');
      await app.enter(Strings.password, testPassword);
      for (final (label, path) in [
        (Strings.titleTerms, AppRoutes.terms),
        (Strings.titlePrivacy, AppRoutes.privacy),
      ]) {
        await app.tap(label);
        expect(app.path, path);
        await app.back();
      }
      expect(find.byType(AppTextField), findsWidgets);
      expect(
        tester
            .widget<TextField>(app.field(Strings.displayName))
            .controller!
            .text,
        'Derya Aksoy',
      );
      expect(
        tester.widget<TextField>(app.field(Strings.password)).controller!.text,
        testPassword,
      );
    });
  });

  test('only an address counts as one', () {
    expect(parseSupportEmail(testSupport), testSupport);
    for (final value in ['', 'x', 'a@b', 'a b@c.de', 'a@b.de?cc=x@y.de']) {
      expect(parseSupportEmail(value), isNull, reason: value);
    }
  });
}
