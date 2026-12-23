import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:serverhelm/core/bootstrap.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/main.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/providers/app_providers.dart';
import 'package:serverhelm/services/app_links.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';

import 'app.dart';
import 'fake_api.dart';

/// Signed-in state for a test, or signed out.
enum TestSession { signedOut, unverified, verified }

/// The whole app with the fake API.
class TestApp {
  TestApp._(this.tester, this.container, this.store);

  /// Starts the app like Android does: with the values left in [store], and with
  /// [link] when a link opened it.
  static Future<TestApp> start(
    WidgetTester tester, {
    TestSession session = TestSession.signedOut,
    MemorySecureStore? store,
    String link = '/',
  }) async {
    setScreen(tester, portrait);
    store ??= MemorySecureStore();
    if (session != TestSession.signedOut) {
      final manager = SessionManager(store);
      await manager.open(
        AuthResponse(
          accessToken: 'test-access-1',
          refreshToken: 'test-refresh-1',
          user: testUser(verified: session == TestSession.verified),
        ),
      );
    }
    tester.platformDispatcher.defaultRouteNameTestValue = link;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final container = await createAppContainer(
      AppConfig(
        apiBaseUrl: Uri.parse('https://serverhelm.invalid'),
        useFakeApi: true,
      ),
      store: store,
      assets: DiskAssets(),
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ServerHelmApp(),
      ),
    );
    await tester.pumpAndSettle();
    return TestApp._(tester, container, store);
  }

  final WidgetTester tester;
  final ProviderContainer container;
  final MemorySecureStore store;

  SessionManager get session => container.read(sessionManagerProvider);
  AppLinks get links => container.read(appLinksProvider);
  GoRouter get router => GoRouter.of(
    tester.element(find.byType(Navigator, skipOffstage: false).last),
  );

  /// Path of the page on top.
  String get path => router.state.uri.path;

  Future<void> go(String location) async {
    router.go(location);
    await tester.pumpAndSettle();
  }

  Future<void> push(String location) async {
    router.push<void>(location).ignore();
    await tester.pumpAndSettle();
  }

  /// The system's back button. Returns `false` when it would close the app.
  Future<bool> back() async {
    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    return handled;
  }

  /// A link is opened while the app is running.
  Future<void> openLink(String link) async {
    await tester.binding.handlePushRoute(link);
    await tester.pumpAndSettle();
  }

  Future<void> signIn({String id = 'user-1', bool verified = true}) async {
    await session.open(
      AuthResponse(
        accessToken: 'test-access-$id',
        refreshToken: 'test-refresh-$id',
        user: testUser(id: id, verified: verified),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> signOut([SessionEndReason? reason]) async {
    session.close(reason);
    await tester.pumpAndSettle();
  }
}
