import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/providers/push_provider.dart';
import 'package:serverhelm/providers/update_provider.dart';
import 'package:serverhelm/services/push_service.dart';
import 'package:serverhelm/services/releases.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/fake_push.dart';
import '../support/fake_releases.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// The notice about a new version of the app (docs/12, Yeni sürüm bildirimi).
void main() {
  const next = 'ServerHelm 9.10.0 (900)';
  final row = find.text(Strings.newVersion('9.10.0'));

  Future<TestApp> start(
    WidgetTester tester, {
    TestSession session = TestSession.verified,
    FakeReleases? releases,
    FakePush? push,
    ServerHttp? http,
    Map<String, Object>? preferences = const {},
  }) async {
    // Closes the one before.
    await tester.pumpWidget(const SizedBox());
    return TestApp.start(
      tester,
      session: session,
      releases: releases,
      push: push,
      http: http,
      preferences: preferences,
    );
  }

  group('the row', () {
    testWidgets('opens the download from the overview and the settings', (
      tester,
    ) async {
      final browser = FakeBrowser(tester);
      final app = await start(tester, releases: FakeReleases(next));
      await app.tapCentered(row);
      await app.go(AppRoutes.settings);
      await app.tapCentered(find.text(Strings.newVersionSetting('9.10.0')));
      expect(browser.calls.map((call) => call.method), ['open', 'open']);
      expect(find.byType(GlassSnackbar), findsNothing);
    });

    testWidgets('is there without a server too', (tester) async {
      await start(tester, releases: FakeReleases(next), http: ServerHttp());
      expect(row, findsOneWidget);
      expect(find.text(Strings.noServers), findsOneWidget);
    });

    testWidgets('says when no browser opens', (tester) async {
      FakeBrowser(tester, opens: false);
      final app = await start(tester, releases: FakeReleases(next));
      await app.tapCentered(row);
      expect(find.text(Strings.downloadFailed), findsOneWidget);
    });

    testWidgets('needs a higher version', (tester) async {
      for (final title in [
        'ServerHelm $appVersion (900)',
        'ServerHelm 0.9.0 (900)',
        'ServerHelm 900',
      ]) {
        final app = await start(tester, releases: FakeReleases(title));
        expect(find.textContaining('Yeni sürüm'), findsNothing, reason: title);
        expect(app.container.read(updateProvider), isNull);
      }
    });

    testWidgets('goes when the version is installed', (tester) async {
      await start(tester, preferences: {'update.latest': appVersion});
      expect(find.textContaining('Yeni sürüm'), findsNothing);
      // Damaged values are no version.
      await start(
        tester,
        preferences: {'update.latest': 5, 'update.checked': 'x'},
      );
      expect(find.textContaining('Yeni sürüm'), findsNothing);
    });
  });

  group('the app looks', () {
    testWidgets('once a day, and keeps the result', (tester) async {
      final releases = FakeReleases(next);
      final app = await start(tester, releases: releases);
      expect(releases.requests, 1);
      await app.sleep(const Duration(hours: 23));
      await app.settle();
      expect(releases.requests, 1);

      final second = FakeReleases();
      await start(tester, releases: second, preferences: null);
      expect(second.requests, 0);
      expect(row, findsOneWidget);
    });

    testWidgets('again the next day, when it comes to the front', (
      tester,
    ) async {
      final releases = FakeReleases();
      final app = await start(tester, releases: releases);
      releases.title = next;
      await app.sleep(const Duration(days: 1));
      await app.settle();
      expect(releases.requests, 2);
      expect(row, findsOneWidget);
    });

    testWidgets('silently: an error counts as a look', (tester) async {
      final releases = FakeReleases();
      final app = await start(
        tester,
        releases: releases,
        preferences: {'update.latest': '9.10.0'},
      );
      expect(find.byType(GlassSnackbar), findsNothing);
      // What was found before stays.
      expect(row, findsOneWidget);
      await app.sleep(const Duration(hours: 1));
      await app.settle();
      expect(releases.requests, 1);
    });

    testWidgets('again when the clock was wrong', (tester) async {
      final releases = FakeReleases(next);
      final later = DateTime.now().add(const Duration(days: 900));
      await start(
        tester,
        releases: releases,
        preferences: {'update.checked': later.millisecondsSinceEpoch},
      );
      expect(releases.requests, 1);
    });

    testWidgets('only once at a time', (tester) async {
      final releases = FakeReleases(next)..gate = Completer();
      final push = FakePush();
      final app = await start(tester, releases: releases, push: push);
      push.receive(const UpdatePush());
      await app.settle();
      expect(releases.requests, 1);
      releases.gate!.complete();
      await app.settle();
      expect(row, findsOneWidget);
    });
  });

  group('a push', () {
    testWidgets('leads to a look at once, without a message', (tester) async {
      final releases = FakeReleases();
      final push = FakePush();
      final app = await start(tester, releases: releases, push: push);
      expect(row, findsNothing);
      releases.title = next;
      push.receive(const UpdatePush());
      await app.settle();
      expect(releases.requests, 2);
      expect(row, findsOneWidget);
      expect(find.byType(GlassSnackbar), findsNothing);
    });

    testWidgets('that is tapped opens the overview and the download', (
      tester,
    ) async {
      final browser = FakeBrowser(tester);
      final push = FakePush();
      final app = await start(tester, push: push);
      await app.go(AppRoutes.settings);
      await app.tapButton(Strings.signOut);
      push.open(const UpdatePush());
      await app.settle();
      expect(find.text(Strings.signOutText), findsNothing);
      expect(app.path, AppRoutes.home);
      expect(browser.calls, hasLength(1));
    });

    testWidgets('that is tapped over unsaved changes', (tester) async {
      FakeBrowser(tester);
      final push = FakePush();
      final app = await start(tester, push: push);
      await app.go(AppRoutes.settings);
      await app.tapCentered(find.text(Strings.editProfile));
      await app.enter(Strings.displayName, 'Yeni Ad');
      push.open(const UpdatePush());
      await app.settle();
      expect(find.text(Strings.discardTitle), findsOneWidget);
    });

    testWidgets('that starts the app does the same', (tester) async {
      final browser = FakeBrowser(tester);
      final app = await start(
        tester,
        push: FakePush(launch: const UpdatePush()),
      );
      expect(app.path, AppRoutes.home);
      expect(browser.calls, hasLength(1));
    });

    testWidgets('without a session opens only the download', (tester) async {
      final browser = FakeBrowser(tester, opens: false);
      final app = await start(
        tester,
        session: TestSession.signedOut,
        push: FakePush(launch: const UpdatePush()),
      );
      expect(app.path, AppRoutes.login);
      expect(browser.calls, hasLength(1));
      expect(find.text(Strings.downloadFailed), findsOneWidget);
      // It does not wait for the sign-in.
      await app.logIn();
      expect(browser.calls, hasLength(1));
    });

    testWidgets('cannot change the address', (tester) async {
      final browser = FakeBrowser(tester);
      final push = FakePush();
      final app = await start(tester, push: push);
      push.open(
        parsePush(
          title: 'x',
          body: 'x',
          data: {
            'type': 'app_update',
            'version': 'https://example.com',
            'url': 'https://example.com',
            'alert_id': cpuAlert,
          },
        )!,
      );
      await app.settle();
      expect(app.path, AppRoutes.home);
      // The address is not even a part of the call.
      expect(browser.calls.single.method, 'open');
      expect(browser.calls.single.arguments, isNull);
    });

    test('the address is fixed in the app', () {
      expect(
        File('android/app/src/main/kotlin/com/serverhelm/app/MainActivity.kt')
            .readAsStringSync(),
        contains(
          '"https://github.com/Mustafayildiiz/ServerHelm/releases/latest/download/ServerHelm.apk"',
        ),
      );
    });
  });

  group('the subscription', () {
    testWidgets('lasts as long as the session', (tester) async {
      final push = FakePush();
      final app = await start(
        tester,
        session: TestSession.signedOut,
        push: push,
      );
      // The last session may have left one that had no connection.
      expect(push.calls, ['start', 'unsubscribe', 'deleteToken']);
      await app.signIn();
      expect(push.topics, {updateTopic});
      await app.signOut();
      expect(push.topics, isEmpty);
      expect(push.calls.skip(push.calls.length - 2), [
        'unsubscribe',
        'deleteToken',
      ]);
    });

    testWidgets('that is still under way ends with the session', (
      tester,
    ) async {
      final slow = Completer<void>();
      final push = FakePush()..onSubscribe = () => slow.future;
      final app = await start(tester, push: push);
      await app.signOut();
      slow.complete();
      await app.settle();
      expect(push.topics, isEmpty);
      expect(push.current, isNull);
    });

    testWidgets('belongs to the second of two quick users', (tester) async {
      final slow = Completer<void>();
      final push = FakePush()..onSubscribe = () => slow.future;
      final app = await start(tester, push: push);
      await app.signOut();
      await app.signIn(id: viewerId);
      push.onSubscribe = null;
      slow.complete();
      await app.settle();
      expect(push.topics, {updateTopic});
    });

    testWidgets('is tried again when the app comes back', (tester) async {
      final push = FakePush()
        ..onSubscribe = () async => throw PlatformException(code: 'test');
      final app = await start(tester, push: push);
      expect(push.topics, isEmpty);
      expect(find.byType(GlassSnackbar), findsNothing);
      push.onSubscribe = null;
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(push.topics, {updateTopic});
      // Once is enough.
      final calls = push.calls.length;
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(push.calls, hasLength(calls));
    });

    testWidgets('of a new token is tried again too', (tester) async {
      final push = FakePush();
      final app = await start(tester, push: push);
      push
        ..onSubscribe = (() async => throw PlatformException(code: 'test'))
        ..renew('test-device-new');
      await app.settle();
      expect(push.topics, isEmpty);
      push.onSubscribe = null;
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(push.topics, {updateTopic});
    });

    testWidgets('does not need the backend and follows the token', (
      tester,
    ) async {
      final http = ServerHttp()..on['POST /devices'] = noConnection;
      final push = FakePush();
      final app = await start(tester, http: http, push: push);
      expect(push.topics, {updateTopic});
      push.renew('test-device-new');
      await app.settle();
      expect(push.topics, {updateTopic});
      expect(app.container.read(pushProvider), isTrue);
    });
  });

  group('GitHub', () {
    test('is asked for the title, without a session', () async {
      final http = FakeHttp((_) => jsonAnswer(200, {'name': next, 'id': 1}));
      expect(await GitHubReleases(adapter: http).latestTitle(), next);
      final request = http.requests.single;
      expect(request.uri.toString(), GitHubReleases.address);
      expect(request.token, isNull);
    });

    test('may answer anything', () async {
      for (final answer in <Answer>[
        noConnection,
        (_) => jsonAnswer(404, {'message': 'Not Found'}),
        (_) => jsonAnswer(403, {'message': 'rate limit'}),
        (_) => jsonAnswer(200, {'name': null}),
        (_) => jsonAnswer(200, [1]),
        (_) => htmlAnswer(200),
      ]) {
        final releases = GitHubReleases(adapter: FakeHttp(answer));
        expect(await releases.latestTitle(), isNull);
      }
    });
  });
}
