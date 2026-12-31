import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/auth_steps.dart';
import '../support/console_scenes.dart';
import '../support/fake_api.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// Names of the widgets that are built while [body] runs.
Future<Set<String>> _built(Future<void> Function() body) async {
  final built = <String>{};
  debugOnRebuildDirtyWidget = (element, _) =>
      built.add('${element.widget.runtimeType}');
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

/// Everything that a screen or the sheet consists of.
const _expensive = {
  'HomeScreen',
  'ServerListScreen',
  'ServerDetailScreen',
  'AppPage',
  'AppPageColumns',
  'AppPageList',
  'AutoRefresh',
  'Consumer',
  'ServerSummaryCard',
  'ServerCard',
  'CardCarousel',
  'Gauge',
  'AlertRow',
  'ListGroup',
  'SettingRow',
  'SurfaceCard',
  'GlassTopBar',
  'GlassTabBar',
  'GlassSheet',
  'ServerFormFields',
  'AppTextField',
  'TextField',
  'SubmitButton',
  'AppButton',
  'Text',
};

/// "Sunucuyu düzenle" on the real screens. test/widgets/performance_test.dart checks the
/// parts alone.
void main() {
  final sheet = find.byType(GlassSheet);

  Future<void> frames(WidgetTester tester, int milliseconds) async {
    for (var time = 0; time < milliseconds; time += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  for (final (name, path) in [
    ('home', AppRoutes.home),
    ('the list', AppRoutes.servers),
    ('the detail', AppRoutes.server(homeServer)),
  ]) {
    testWidgets('editing a server from $name builds nothing while it moves', (
      tester,
    ) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(path);
      final pencil = find.bySemanticsLabel(
        Strings.editServerNamed('Ev Sunucusu'),
      );
      // In the middle: the menu covers the edge.
      await Scrollable.ensureVisible(tester.element(pencil), alignment: 0.5);
      await tester.pump();
      await tester.tap(pencil);
      await tester.pump();
      expect(sheet, findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);

      final top = tester.getRect(sheet).top;
      final whileOpening = await _built(() => frames(tester, 352));
      expect(tester.getRect(sheet).top, lessThan(top - 200));
      expect(whileOpening.intersection(_expensive), isEmpty);
      // The slide itself, so that the hook is known to work.
      expect(whileOpening, contains('SlideTransition'));

      await tester.showKeyboard(app.field(Strings.serverName));
      await tester.pumpAndSettle();
      final whileTyping = await _built(() async {
        for (var height = 30.0; height <= 300; height += 30) {
          tester.view.viewInsets = FakeViewPadding(bottom: height);
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(tester.getRect(sheet).bottom, 500);
      expect(whileTyping.intersection(_expensive), isEmpty);
      expect(whileTyping, contains('AboveKeyboard'));

      tester.view.viewInsets = FakeViewPadding.zero;
      await app.back();
    });
  }

  testWidgets(
    'typing in the console and its keyboard build only what changes',
    (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(AppRoutes.console(homeServer));
      await app.run('status');
      await tester.showKeyboard(app.consoleInput);
      await tester.pumpAndSettle();
      const rest = {
        ..._expensive,
        'ConsoleScreen',
        'ConsolePanel',
        'ConsoleOutput',
        'ConsoleHeading',
        'ConsoleRow',
      };
      final whileOpening = await _built(() async {
        for (var height = 30.0; height <= 300; height += 30) {
          tester.view.viewInsets = FakeViewPadding(bottom: height);
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(whileOpening.intersection(rest), isEmpty);
      expect(whileOpening, contains('PageAboveKeyboard'));
      expect(tester.getRect(find.byType(ConsolePanel)).bottom, 500);

      final whileTyping = await _built(() => app.type('r'));
      expect(app.chips, ['restart']);
      expect(whileTyping.intersection({...rest}..remove('Text')), isEmpty);
      // So that the hook is known to work.
      expect(whileTyping, contains('ValueListenableBuilder<TextEditingValue>'));
    },
  );

  testWidgets('swiping the servers builds only the dots', (tester) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    final row = find.byType(CardCarousel);
    final cards = find.byType(ServerCard, skipOffstage: false);
    final first = tester.getTopLeft(cards.first).dx;
    final finger = await tester.startGesture(tester.getCenter(row));
    final whileSwiping = await _built(() async {
      for (var i = 0; i < 12; i++) {
        await finger.moveBy(const Offset(-16, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(tester.getTopLeft(cards.first).dx, lessThan(first - 150));
    expect(whileSwiping.intersection(_expensive), isEmpty);
    // So that the hook is known to work.
    expect(whileSwiping, contains('ValueListenableBuilder<Key?>'));

    // At rest the sections of the other server appear, and nothing else changes.
    final atRest = await _built(() async {
      await finger.up();
      await frames(tester, 640);
    });
    expect(tester.getTopLeft(cards.first).dx, lessThan(first - 300));
    expect(
      atRest.intersection(const {
        'HomeScreen',
        'AppPage',
        'AutoRefresh',
        'ServerCard',
        'Gauge',
        'GlassTopBar',
        'GlassTabBar',
      }),
      isEmpty,
    );
    expect(atRest, contains('CardCarousel'));
    // Each card is a layer that only moves.
    for (final card in cards.evaluate()) {
      expect(
        find
            .ancestor(
              of: find.byElementPredicate((element) => element == card),
              matching: find.byType(RepaintBoundary),
            )
            .evaluate()
            .first
            .size,
        card.size,
      );
    }
    await app.settle();
  });

  testWidgets('a refresh without news builds no card again', (tester) async {
    final http = ServerHttp(
      servers: [
        for (final id in ['s1', 's2', 's3'])
          serverJson(
            id,
            name: id,
            values: {
              'capabilities': ['server.view', 'service.view'],
            },
          ),
      ],
    );
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    Future<Set<String>> refresh() => _built(() async {
      await tester.pump(AutoRefresh.usual);
      await app.settle();
    });

    const parts = {'ServerCard', 'Gauge', 'SurfaceCard', 'AppIconButton'};
    // The agent has reported again, with the same values.
    http.servers = [
      for (final server in http.servers)
        {
          ...server,
          'latest_metrics': {
            ...server['latest_metrics']! as Map<String, Object?>,
            'ts': '2026-01-31T14:33:00Z',
          },
        },
    ];
    expect((await refresh()).intersection(parts), isEmpty);
    expect(http.count('GET /servers'), 2);

    http
      ..services = [serviceJson('v1'), serviceJson('v2', name: 'jellyfin')]
      ..commands = [commandJson('c1', status: 'succeeded')];
    await refresh();
    expect(find.byType(ServiceCompactRow), findsNWidgets(2));
    expect(find.byType(CommandRow), findsOneWidget);
    expect(
      (await refresh()).intersection(const {
        'ServerCard',
        'ServiceCompactRow',
        'CommandRow',
        'AppIconButton',
        'MetricCard',
        'LineChart',
      }),
      isEmpty,
    );

    http.servers = [
      {...http.servers.first, 'open_alert_count': 1},
      ...http.servers.skip(1),
    ];
    await refresh();
    expect(find.text('1 açık uyarı', skipOffstage: false), findsWidgets);
  });

  testWidgets('pages change in one frame when "Animasyonlar" is off', (
    tester,
  ) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      preferences: const {'appearance.motion': false},
    );
    app.router.push<void>(AppRoutes.server(homeServer)).ignore();
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(app.path, AppRoutes.server(homeServer));
    await app.settle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(app.path, AppRoutes.home);
    await app.settle();
  });
}
