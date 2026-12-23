import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/main.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

const _halfMinute = Duration(seconds: 30);
const _forbidden = ApiException(ApiErrorCode.forbidden, 'Yetkin yok.');
const _notFound = ApiException(ApiErrorCode.notFound, 'Bulunamadı.');

/// A screen like the ones of M-4 and later: a provider, [AutoRefresh] and [DataView].
class _Screen extends ConsumerWidget {
  const _Screen(this.provider, {this.every, this.onResume = true});

  final FutureProvider<String> provider;
  final Duration? every;
  final bool onResume;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    builder: (context, padding) => AutoRefresh(
      every: every,
      onResume: onResume,
      edgeOffset: padding.top,
      onRefresh: () => ref.refresh(provider.future),
      child: ListView(
        padding: padding,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          DataView(
            value: ref.watch(provider),
            errorTitle: 'Sunucular yüklenemedi',
            onRetry: () => ref.invalidate(provider),
            builder: (_, data) => Text(data),
          ),
          TextButton(
            onPressed: () => showApiError(
              context,
              _forbidden,
              reload: () => ref.invalidate(provider),
            ),
            child: const Text('403'),
          ),
          TextButton(
            onPressed: () => showApiError(context, _notFound),
            child: const Text('404'),
          ),
        ],
      ),
    ),
  );
}

void main() {
  late int loads;
  late Future<String> Function() load;
  late FutureProvider<String> provider;
  late GoRouter router;

  setUp(() {
    loads = 0;
    load = () async => 'data $loads';
    provider = FutureProvider((ref) {
      loads++;
      return load();
    });
  });

  Future<void> start(
    WidgetTester tester, {
    Duration? every,
    bool onResume = true,
    bool settle = true,
  }) async {
    setScreen(tester, portrait);
    Page<void> page(GoRouterState state, Widget child) =>
        MaterialPage(key: state.pageKey, child: child);
    router = GoRouter(
      initialLocation: '/data',
      routes: [
        GoRoute(
          path: '/data',
          pageBuilder: (_, state) =>
              page(state, _Screen(provider, every: every, onResume: onResume)),
        ),
        for (final path in ['/other', AppRoutes.servers])
          GoRoute(
            path: path,
            pageBuilder: (_, state) =>
                page(state, AppPage(builder: (_, _) => Text('at $path'))),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        child: MaterialApp.router(
          theme: AppTheme.dark,
          builder: (_, child) =>
              AppFrame(reduceTransparency: false, child: child!),
          routerConfig: router,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  void hide(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void show(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  Future<void> pull(WidgetTester tester) async {
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
  }

  group('AutoRefresh', () {
    testWidgets('loads once when the screen opens', (tester) async {
      await start(tester);
      await tester.pump(const Duration(minutes: 5));
      expect(loads, 1);
      expect(find.text('data 1'), findsOneWidget);
    });

    testWidgets('loads when pulled down', (tester) async {
      await start(tester);
      await pull(tester);
      expect(loads, 2);
      expect(find.text('data 2'), findsOneWidget);
    });

    testWidgets('loads every 30 seconds while visible', (tester) async {
      await start(tester, every: _halfMinute);
      await tester.pump(const Duration(seconds: 29));
      expect(loads, 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(_halfMinute);
      expect(loads, 3);
    });

    testWidgets('waits for a slow answer', (tester) async {
      await start(tester, every: _halfMinute);
      final answer = Completer<String>();
      load = () => answer.future;
      await tester.pump(_halfMinute);
      await tester.pump(_halfMinute);
      expect(loads, 2);
      expect(find.text('data 1'), findsOneWidget);
      answer.complete('late');
      await tester.pump();
      await tester.pump();
      expect(find.text('late'), findsOneWidget);
      await tester.pump(_halfMinute);
      expect(loads, 3);
    });

    testWidgets('rests in the background and loads on return', (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await start(tester, every: _halfMinute);
      hide(tester);
      await tester.pump(const Duration(minutes: 5));
      expect(loads, 1);
      show(tester);
      await tester.pump();
      expect(loads, 2);
      await tester.pump(_halfMinute);
      expect(loads, 3);
    });

    testWidgets('can ignore the return to the front', (tester) async {
      await start(tester, onResume: false);
      hide(tester);
      show(tester);
      await tester.pump();
      expect(loads, 1);
    });

    testWidgets('ignores a short loss of focus', (tester) async {
      await start(tester);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(loads, 1);
    });

    testWidgets('rests below another page and catches up', (tester) async {
      await start(tester, every: _halfMinute);
      unawaited(router.push('/other'));
      await tester.pumpAndSettle();
      final before = loads;
      await tester.pump(const Duration(minutes: 5));
      expect(loads, before);
      router.pop();
      await tester.pumpAndSettle();
      expect(loads, before + 1);
    });

    testWidgets('keeps the data when a timed refresh fails', (tester) async {
      await start(tester, every: _halfMinute);
      load = () async => throw const ApiException.network();
      await tester.pump(_halfMinute);
      await tester.pump(const Duration(seconds: 1));
      expect(loads, 2);
      expect(find.text('data 1'), findsOneWidget);
      expect(find.byType(FeedbackState), findsNothing);
      expect(find.byType(GlassSnackbar), findsNothing);
    });

    testWidgets('says so when a pulled refresh fails', (tester) async {
      await start(tester);
      load = () async => throw const ApiException.network();
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('data 1'), findsOneWidget);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
    });

    testWidgets('stops when the screen closes', (tester) async {
      await start(tester, every: _halfMinute);
      router.go('/other');
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 5));
      expect(loads, 1);
    });
  });

  group('an error behind a watched provider', () {
    for (final (name, create) in <(String, FutureProvider<String> Function())>[
      (
        'a future',
        () {
          final source = FutureProvider<String>(
            (_) async =>
                loads > 1 ? throw const ApiException.network() : 'source',
          );
          return FutureProvider((ref) {
            loads++;
            ref.invalidate(source);
            return ref.watch(source.future);
          });
        },
      ),
      (
        // Riverpod wraps the error of this one in a `ProviderException`.
        'a value',
        () {
          final source = Provider.family<String, int>(
            (_, load) =>
                load > 1 ? throw const ApiException.network() : 'source',
          );
          return FutureProvider((ref) async => ref.watch(source(++loads)));
        },
      ),
    ]) {
      testWidgets('is handled when it is $name', (tester) async {
        provider = create();
        await start(tester, every: _halfMinute);
        expect(find.text('source'), findsOneWidget);

        await tester.pump(_halfMinute);
        await tester.pump(const Duration(seconds: 1));
        expect(loads, greaterThan(1));
        expect(tester.takeException(), isNull);
        expect(find.text('source'), findsOneWidget);
        expect(find.text(Strings.errorNetwork), findsNothing);

        await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        expect(find.text('source'), findsOneWidget);
        expect(find.text(Strings.errorNetwork), findsOneWidget);
      });
    }
  });

  group('DataView', () {
    testWidgets('shows loading, error and data', (tester) async {
      var answer = Completer<String>();
      load = () => answer.future;
      await start(tester, settle: false);
      expect(find.text(Strings.loading), findsOneWidget);

      answer.completeError(const ApiException.network());
      await tester.pumpAndSettle();
      expect(find.text('Sunucular yüklenemedi'), findsOneWidget);
      expect(find.text(Strings.errorNetwork), findsOneWidget);

      answer = Completer();
      await tester.tap(find.text(Strings.retry));
      await tester.pump();
      expect(find.text(Strings.loading), findsOneWidget);
      answer.complete('there');
      await tester.pumpAndSettle();
      expect(find.text('there'), findsOneWidget);
    });

    testWidgets('hides data after a 403', (tester) async {
      await start(tester, every: _halfMinute);
      load = () async => throw _forbidden;
      await tester.pump(_halfMinute);
      await tester.pumpAndSettle();
      expect(find.text('data 1'), findsNothing);
      expect(find.text('Yetkin yok.'), findsOneWidget);
    });

    testWidgets('leaves to the list after a 404', (tester) async {
      load = () async => throw _notFound;
      await start(tester, settle: false);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('at ${AppRoutes.servers}'), findsOneWidget);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);
    });

    testWidgets('has a general text for other errors', (tester) async {
      load = () async => throw StateError('secret');
      await start(tester);
      expect(find.text(Strings.errorInternal), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
    });

    testWidgets('sees the cause behind a watched provider', (tester) async {
      final failing = FutureProvider<String>((_) async => throw _forbidden);
      provider = FutureProvider((ref) => ref.watch(failing.future));
      await start(tester);
      expect(find.text('Yetkin yok.'), findsOneWidget);
    });
  });

  group('showApiError', () {
    testWidgets('403 shows the message and loads again', (tester) async {
      await start(tester);
      await tester.tap(find.text('403'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Yetkin yok.'), findsOneWidget);
      expect(loads, 2);
    });

    testWidgets('404 leaves to the list', (tester) async {
      await start(tester);
      await tester.tap(find.text('404'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('at ${AppRoutes.servers}'), findsOneWidget);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);
    });
  });
}
