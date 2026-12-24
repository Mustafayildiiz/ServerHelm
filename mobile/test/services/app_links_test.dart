import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/services/app_links.dart';
import 'package:serverhelm/services/secure_store.dart';

import '../support/fake_api.dart';
import '../support/test_app.dart';

const _host = 'https://serverhelm.invalid';
const _code = 'AAAA-BBBB-CCCC';
const _token = 'test-reset-token';

void main() {
  group('a link', () {
    late AppLinks links;

    setUp(() => links = AppLinks(MemorySecureStore()));

    test('is recognised with and without a host', () {
      for (final prefix in ['', _host]) {
        expect(links.open(Uri.parse('$prefix/davet/$_code')), AppLink.invite);
        expect(links.inviteCode.value, _code);
        expect(
          links.open(Uri.parse('$prefix/sifirla/$_token')),
          AppLink.passwordReset,
        );
        expect(links.resetToken.value, _token);
      }
    });

    test('of any other form is ignored', () {
      for (final link in [
        '/',
        '',
        '/home',
        '/davet',
        '/davet/',
        '/davet/a/b',
        '/davet/a b',
        '/davet/%ff',
        '/davet/%2e%2e',
        '/davet/${'A' * 33}',
        '/sifirla/${'A' * 257}',
        '/sifirla/a?b=c/../d%00',
        '/servers/s1',
      ]) {
        final uri = Uri.parse(link);
        if (link.startsWith('/sifirla/a?')) {
          // Only the path counts.
          expect(links.open(uri), AppLink.passwordReset);
          expect(links.resetToken.value, 'a');
          links.clearResetToken();
          continue;
        }
        expect(links.open(uri), isNull, reason: link);
      }
      expect(links.inviteCode.value, isNull);
      expect(links.resetToken.value, isNull);
    });
  });

  test('only the invite code is stored', () async {
    final store = MemorySecureStore();
    final links = AppLinks(store)
      ..open(Uri.parse('/davet/$_code'))
      ..open(Uri.parse('/sifirla/$_token'));
    await links.stored;
    expect(store.values.values, [_code]);

    final restarted = AppLinks(store);
    await restarted.restore();
    expect(restarted.inviteCode.value, _code);
    expect(restarted.resetToken.value, isNull);

    restarted.clearInviteCode();
    await restarted.stored;
    expect(store.values, isEmpty);
  });

  for (final cold in [true, false]) {
    group(cold ? 'at the start of the app' : 'while the app runs', () {
      Future<TestApp> open(
        WidgetTester tester,
        TestSession session,
        String link,
      ) async {
        if (cold) {
          return TestApp.start(tester, session: session, link: '$_host$link');
        }
        final app = await TestApp.start(tester, session: session);
        await app.openLink('$_host$link');
        return app;
      }

      testWidgets('an invite opens for a verified user', (tester) async {
        final app = await open(tester, TestSession.verified, '/davet/$_code');
        expect(app.path, AppRoutes.acceptInvite);
        expect(find.text(_code), findsOneWidget);
        // Taken over by the screen, so the next start is a normal one.
        expect(app.links.inviteCode.value, isNull);
        expect(app.store.values.values, isNot(contains(_code)));
      });

      testWidgets('an invite waits for the login', (tester) async {
        final app = await open(tester, TestSession.signedOut, '/davet/$_code');
        expect(app.path, AppRoutes.login);
        expect(app.store.values.values, [_code]);

        await app.signIn();
        expect(app.path, AppRoutes.acceptInvite);
        expect(find.text(_code), findsOneWidget);
      });

      testWidgets('an invite waits for the verification', (tester) async {
        final app = await open(tester, TestSession.unverified, '/davet/$_code');
        expect(app.path, AppRoutes.verifyEmail);
        expect(app.links.inviteCode.value, _code);

        await app.signIn();
        expect(app.path, AppRoutes.verifyEmailDone);
        await app.go(AppRoutes.start);
        expect(app.path, AppRoutes.acceptInvite);
      });

      for (final session in TestSession.values) {
        testWidgets('a reset link opens when ${session.name}', (tester) async {
          final app = await open(tester, session, '/sifirla/$_token');
          expect(app.path, AppRoutes.resetPassword);
          expect(app.links.resetToken.value, _token);
          expect(app.store.values.values, isNot(contains(_token)));
        });
      }

      testWidgets('another link changes nothing', (tester) async {
        final app = await open(tester, TestSession.verified, '/servers/s1');
        expect(app.path, AppRoutes.home);
      });
    });
  }

  testWidgets('an invite survives a restart before the login', (tester) async {
    final app = await TestApp.start(tester, link: '$_host/davet/$_code');
    await tester.pumpWidget(const SizedBox());
    final restarted = await TestApp.start(tester, store: app.store);
    expect(restarted.path, AppRoutes.login);
    await restarted.signIn();
    expect(restarted.path, AppRoutes.acceptInvite);
    expect(find.text(_code), findsOneWidget);
  });

  testWidgets('a second invite replaces the first one', (tester) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(AppRoutes.server(homeServer));
    await app.openLink('$_host/davet/$_code');
    await app.openLink('$_host/davet/DDDD-DDDD-DDDD');
    expect(find.text('DDDD-DDDD-DDDD'), findsOneWidget);
    expect(find.text(_code), findsNothing);

    expect(await app.back(), isTrue);
    expect(app.path, AppRoutes.server(homeServer));
  });

  testWidgets('no secret reaches a route or the console', (tester) async {
    final printed = <String>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
    addTearDown(() => debugPrint = original);

    for (final session in TestSession.values) {
      for (final link in ['/davet/$_code', '/sifirla/$_token']) {
        final app = await TestApp.start(
          tester,
          session: session,
          link: '$_host$link',
        );
        await app.openLink('$_host$link');
        final locations = [
          app.router.state.uri,
          app.router.routeInformationProvider.value.uri,
          app.router.routerDelegate.currentConfiguration.uri,
        ].join('\n');
        expect(locations, isNot(contains(_code)));
        expect(locations, isNot(contains(_token)));
        await tester.pumpWidget(const SizedBox());
      }
    }
    debugPrint = original;
    expect(printed.join('\n'), isNot(contains(_code)));
    expect(printed.join('\n'), isNot(contains(_token)));
  });
}
