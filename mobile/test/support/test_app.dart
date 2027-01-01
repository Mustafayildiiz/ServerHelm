import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:serverhelm/core/bootstrap.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/main.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/providers/app_providers.dart';
import 'package:serverhelm/providers/notification_providers.dart';
import 'package:serverhelm/providers/push_provider.dart';
import 'package:serverhelm/providers/server_providers.dart';
import 'package:serverhelm/providers/update_provider.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/repositories/fake/fake_repositories.dart';
import 'package:serverhelm/services/app_links.dart';
import 'package:serverhelm/services/intro_store.dart';
import 'package:serverhelm/services/releases.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'fake_api.dart';
import 'fake_push.dart';
import 'fake_scanner.dart';

/// Signed-in state for a test, or signed out.
enum TestSession { signedOut, unverified, verified }

/// The whole app with the fake API.
class TestApp {
  TestApp._(this.tester, this.container, this.store, this._clock);

  /// Starts the app like Android does: with the values left in [store], and with
  /// [link] when a link opened it.
  ///
  /// [userId] is who [TestSession.verified] signs in to the fake API.
  ///
  /// [preferences] is what the phone has stored; `null` keeps what the last start left.
  ///
  /// [push] is Firebase, which other tests do not have; [permission] is that of
  /// Android to show notifications.
  ///
  /// [intro] is for a phone that has not shown the introduction yet.
  ///
  /// [releases] is GitHub, which other tests do not have.
  ///
  /// [http] answers instead of the fake API, through the real network layer.
  static Future<TestApp> start(
    WidgetTester tester, {
    TestSession session = TestSession.signedOut,
    String userId = ownerId,
    MemorySecureStore? store,
    String link = '/',
    HttpClientAdapter? http,
    FakeScanner? scanner,
    FakePush? push,
    FakePermission? permission,
    Releases? releases,
    String? supportEmail,
    bool intro = false,
    bool opening = false,
    Size size = portrait,
    Map<String, Object>? preferences = const {},
  }) async {
    setScreen(tester, size);
    if (preferences == null) {
      SharedPreferences.resetStatic();
    } else {
      SharedPreferences.setMockInitialValues({
        IntroStore.seenKey: !intro,
        ...preferences,
      });
    }
    store ??= MemorySecureStore();
    final clock = _AppClock(tester);
    if (session != TestSession.signedOut) {
      final manager = SessionManager(store);
      await manager.open(
        AuthResponse(
          accessToken: 'test-access-1',
          refreshToken: 'test-refresh-1',
          user: switch (session) {
            // A user that the fake API knows.
            TestSession.verified when http == null => testUser(id: userId),
            _ => testUser(verified: session == TestSession.verified),
          },
        ),
      );
    }
    tester.platformDispatcher.defaultRouteNameTestValue = link;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final container = await createAppContainer(
      AppConfig(
        apiBaseUrl: Uri.parse('https://serverhelm.invalid'),
        useFakeApi: http == null,
        supportEmail: supportEmail,
      ),
      store: store,
      assets: DiskAssets(),
      adapter: http,
      now: clock.now,
      overrides: [
        if (scanner != null) qrScannerProvider.overrideWithValue(scanner),
        if (push != null) pushServiceProvider.overrideWithValue(push),
        if (releases != null) releasesProvider.overrideWithValue(releases),
        if (push != null || permission != null)
          notificationPermissionProvider.overrideWithValue(
            permission ?? FakePermission(),
          ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        // For tool/screens.dart.
        child: RepaintBoundary(child: ServerHelmApp(opening: opening)),
      ),
    );
    final app = TestApp._(tester, container, store, clock);
    // The tests of the opening look at its single moments.
    if (!opening) await app.settle();
    return app;
  }

  final WidgetTester tester;
  final ProviderContainer container;
  final MemorySecureStore store;
  final _AppClock _clock;

  /// What the app takes for the current time.
  DateTime get now => _clock.now();

  /// The phone sleeps: time goes on, but no timer runs.
  Future<void> sleep(Duration time) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    _clock.slept += time;
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  /// Behind the fake API, `null` with other answers.
  FakeBackend? get backend =>
      switch (container.read(repositoriesProvider).servers) {
        FakeServerRepository(:final backend) => backend,
        _ => null,
      };

  /// Waits until nothing moves and every request is answered. Neither a quiet refresh
  /// nor "Yükleniyor…" has an animation, so `pumpAndSettle` alone would not wait.
  Future<void> settle() async {
    await tester.pumpAndSettle();
    for (var i = 0; i < 20 && _isLoading; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
    }
  }

  bool get _isLoading =>
      (backend?.isBusy ?? false) ||
      find.text(Strings.loading).evaluate().isNotEmpty;

  SessionManager get session => container.read(sessionManagerProvider);
  AppLinks get links => container.read(appLinksProvider);
  GoRouter get router => GoRouter.of(
    tester.element(find.byType(Navigator, skipOffstage: false).last),
  );

  /// Path of the page on top.
  String get path => router.state.uri.path;

  Future<void> go(String location) async {
    router.go(location);
    await settle();
  }

  /// Taps a tab of the menu.
  Future<void> openTab(AppDestination destination) async {
    await tester.tap(menuTab(destination));
    await settle();
  }

  /// Swipes the row of servers on the overview to the next card.
  Future<void> swipeCards({int times = 1}) async {
    for (var i = 0; i < times; i++) {
      await tester.fling(find.byType(CardCarousel), const Offset(-150, 0), 800);
      await settle();
    }
  }

  Future<void> push(String location) async {
    router.push<void>(location).ignore();
    await settle();
  }

  /// The system's back button. Returns `false` when it would close the app.
  Future<bool> back() async {
    final handled = await tester.binding.handlePopRoute();
    await settle();
    return handled;
  }

  /// A link is opened while the app is running.
  Future<void> openLink(String link) async {
    await tester.binding.handlePushRoute(link);
    await settle();
  }

  Future<void> signIn({String id = ownerId, bool verified = true}) async {
    await session.open(
      AuthResponse(
        accessToken: 'test-access-$id',
        refreshToken: 'test-refresh-$id',
        user: testUser(id: id, verified: verified),
      ),
    );
    await settle();
  }

  Future<void> signOut([SessionEndReason? reason]) async {
    session.close(reason);
    await settle();
  }
}

/// Follows the time that a test pumps.
class _AppClock {
  _AppClock(this._tester);

  final WidgetTester _tester;
  Duration slept = Duration.zero;

  DateTime now() => _tester.binding.clock.now().add(slept);
}
