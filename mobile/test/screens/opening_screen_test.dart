import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/services/appearance_store.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

void main() {
  const frame = Duration(milliseconds: 20);

  /// The login screen shows the name too, but there it follows the text size.
  final cover = find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        widget.data == Strings.appName &&
        widget.textScaler == TextScaler.noScaling,
  );

  /// Starts on the overview. The servers arrive when [answer] completes.
  Future<TestApp> startWith(
    WidgetTester tester,
    Completer<void> answer, {
    Map<String, Object> preferences = const {},
    Size size = portrait,
  }) {
    final http = ServerHttp(servers: [serverJson('s1')]);
    final normal = http.answer;
    http.answer = (request) async {
      if (request.path == '/servers') await answer.future;
      return normal(request);
    };
    return TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
      opening: true,
      preferences: preferences,
      size: size,
    );
  }

  /// Milliseconds until the cover is gone, at most two seconds.
  Future<int> timeUntilGone(WidgetTester tester) async {
    var time = 0;
    while (cover.evaluate().isNotEmpty && time < 2000) {
      await tester.pump(frame);
      time += frame.inMilliseconds;
    }
    return time;
  }

  final whole = (AppMotion.opening + AppMotion.openingExit).inMilliseconds;

  testWidgets('a slow answer does not keep it longer than its movement', (
    tester,
  ) async {
    final answer = Completer<void>();
    final app = await startWith(tester, answer);

    expect(cover, findsOneWidget);
    expect(await timeUntilGone(tester), closeTo(whole, 80));
    expect(find.byType(ServerCard), findsNothing);

    answer.complete();
    await app.settle();
    expect(find.text('Ev Sunucusu'), findsWidgets);
  });

  testWidgets('it leaves as soon as the overview has its servers', (
    tester,
  ) async {
    final answer = Completer<void>();
    final app = await startWith(tester, answer);
    await tester.pump(frame * 5);

    answer.complete();
    final rest = await timeUntilGone(tester);

    expect(rest, lessThanOrEqualTo(AppMotion.openingExit.inMilliseconds + 80));
    await app.settle();
    expect(find.text('Ev Sunucusu'), findsWidgets);
  });

  testWidgets('it leaves when the servers cannot be loaded', (tester) async {
    final answer = Completer<void>();
    final app = await startWith(tester, answer);
    await tester.pump(frame * 5);

    answer.completeError(StateError('test'));
    final rest = await timeUntilGone(tester);

    expect(rest, lessThanOrEqualTo(AppMotion.openingExit.inMilliseconds + 80));
    await app.settle();
  });

  testWidgets('the login screen has nothing to wait for', (tester) async {
    final app = await TestApp.start(tester, opening: true);

    expect(cover, findsOneWidget);
    expect(
      await timeUntilGone(tester),
      lessThanOrEqualTo(AppMotion.openingExit.inMilliseconds + 80),
    );
    await app.settle();
    expect(find.text(Strings.login), findsWidgets);
  });

  testWidgets('what is covered cannot be tapped', (tester) async {
    final answer = Completer<void>();
    final app = await startWith(tester, answer);
    await tester.pump(frame);

    await tester.tap(menuTab(AppDestination.settings), warnIfMissed: false);
    await timeUntilGone(tester);
    answer.complete();
    await app.settle();

    expect(app.path, '/home');
  });

  testWidgets('without animations it never appears', (tester) async {
    final answer = Completer<void>();
    final app = await startWith(
      tester,
      answer,
      preferences: {AppearanceStore.motionKey: false},
    );
    expect(cover, findsNothing);
    answer.complete();
    await app.settle();
  });

  testWidgets('the setting of the phone counts too', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final answer = Completer<void>();
    final app = await startWith(tester, answer);
    expect(cover, findsNothing);
    answer.complete();
    await app.settle();
  });

  testWidgets('a screen reader only hears the app', (tester) async {
    final semantics = tester.ensureSemantics();
    final answer = Completer<void>();
    final app = await startWith(tester, answer);
    expect(find.bySemanticsLabel(Strings.appName), findsNothing);
    answer.complete();
    await app.settle();
    semantics.dispose();
  });

  for (final size in [portrait, landscape]) {
    testWidgets('the name fits below the mark at ${size.width} dp', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final answer = Completer<void>();
      final app = await startWith(tester, answer, size: size);
      await tester.pump(const Duration(milliseconds: 700));

      final name = tester.getRect(cover);
      expect(name.bottom, lessThan(size.height));
      final text = tester.widget<RichText>(
        find.descendant(of: cover, matching: find.byType(RichText)),
      );
      expect(text.text.style?.decoration, TextDecoration.none);
      expect(name.center.dx, closeTo(size.width / 2, 1));
      // Half of the mark.
      expect(name.top, greaterThan(size.height / 2 + 66));
      answer.complete();
      await app.settle();
    });
  }
}
