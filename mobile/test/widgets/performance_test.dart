import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

/// Counts how often it is built.
class _Counter extends StatelessWidget {
  const _Counter(this.counts, {this.child = const SizedBox(height: 48)});

  final List<int> counts;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    counts[0]++;
    return child;
  }
}

/// Opens or closes the keyboard over several frames, like Android does.
Future<void> _keyboard(WidgetTester tester, {required bool open}) async {
  for (var step = 1; step <= 10; step++) {
    final height = 300.0 * (open ? step : 10 - step) / 10;
    tester.view
      ..viewInsets = FakeViewPadding(bottom: height)
      // What is left of the system bar.
      ..padding = FakeViewPadding(
        top: 24,
        bottom: height > 48 ? 0 : 48 - height,
      );
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('sheet over a page', () {
    late List<int> page;
    late List<int> content;

    setUp(() {
      page = [0];
      content = [0];
    });

    Future<void> start(WidgetTester tester, {bool motion = true}) async {
      setScreen(tester, portrait);
      tester.view
        ..viewPadding = const FakeViewPadding(top: 24, bottom: 48)
        ..padding = const FakeViewPadding(top: 24, bottom: 48);
      await tester.pumpWidget(
        testApp(
          AppShell(
            selectedIndex: 0,
            onDestinationSelected: (_) {},
            child: AppPage(
              builder: (context, padding) {
                page[0]++;
                return AppPageColumns(
                  padding: padding,
                  leading: [
                    const TextField(key: ValueKey('search')),
                    TextButton(
                      onPressed: () => showGlassSheet<void>(
                        context,
                        title: 'Sunucuyu düzenle',
                        content: (_) =>
                            _Counter(content, child: const TextField()),
                      ),
                      child: const Text('open'),
                    ),
                  ],
                );
              },
            ),
          ),
          motion: motion,
        ),
      );
    }

    final sheet = find.byType(GlassSheet);

    testWidgets('only moves, both are built once', (tester) async {
      await start(tester);
      final before = page[0];
      await tester.tap(find.text('open'));
      await tester.pump();
      final heights = <double>[];
      for (var time = 0; time < 340; time += 20) {
        heights.add(tester.getTopLeft(sheet).dy);
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(tester.getRect(sheet).bottom, 800);
      expect(heights.first, 800);
      for (var i = 1; i < heights.length; i++) {
        expect(heights[i], lessThanOrEqualTo(heights[i - 1]));
      }
      await tester.pumpAndSettle();
      expect(tester.getRect(sheet).bottom, 800);
      expect(content[0], 1);
      expect(page[0], before);

      await tester.tapAt(const Offset(180, 40));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(sheet, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 21));
      await tester.pump();
      expect(sheet, findsNothing);
      expect(content[0], 1);
      expect(page[0], before);
    });

    testWidgets('has no blur and no layer that fades it', (tester) async {
      await start(tester);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      for (final type in [BackdropFilter, FadeTransition, Opacity]) {
        expect(
          find.ancestor(of: sheet, matching: find.byType(type)),
          findsNothing,
          reason: '$type',
        );
      }
      await tester.pumpAndSettle();
    });

    testWidgets('opens in one frame without animations', (tester) async {
      await start(tester, motion: false);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.getRect(sheet).bottom, 800);
    });

    testWidgets('the keyboard lifts the sheet and leaves the page alone', (
      tester,
    ) async {
      await start(tester);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final before = page[0];
      final behind = tester.getSize(find.byType(AppPageColumns));

      await _keyboard(tester, open: true);
      expect(tester.getRect(sheet).bottom, 500);
      expect(page[0], before);
      expect(content[0], 1);
      expect(tester.getSize(find.byType(AppPageColumns)), behind);

      await _keyboard(tester, open: false);
      expect(tester.getRect(sheet).bottom, 800);
      expect(page[0], before);
      expect(content[0], 1);
      expect(tester.getSize(find.byType(AppPageColumns)), behind);
    });

    testWidgets('the keyboard of a page makes it smaller without a build', (
      tester,
    ) async {
      await start(tester);
      final before = page[0];
      final height = tester.getSize(find.byType(AppPageColumns)).height;
      await _keyboard(tester, open: true);
      expect(tester.getSize(find.byType(AppPageColumns)).height, height - 300);
      expect(page[0], before);
    });
  });

  group('repaint', () {
    LineChart chart(List<double> values, {double maxX = 3}) => LineChart(
      points: [
        for (final (i, value) in values.indexed)
          ChartPoint(i.toDouble(), value),
      ],
      maxX: maxX,
      axisLabels: const ['12:00', '18:00'],
      semanticLabel: 'CPU',
    );

    Gauge gauge(double percent, {StatusKind kind = StatusKind.success}) =>
        Gauge(
          name: 'Ev Sunucusu',
          value: '%34',
          percent: percent,
          status: StatusBadge(kind: kind, label: 'Çevrimiçi'),
          semanticLabel: 'Ev Sunucusu',
        );

    /// The painter of the only drawing below [type], and its own layer.
    CustomPainter painterOf(WidgetTester tester, Type type) => tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(type),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;

    RenderRepaintBoundary layerOf(WidgetTester tester, Type type) =>
        tester.renderObject(
          find.descendant(
            of: find.byType(type),
            matching: find.byType(RepaintBoundary),
          ),
        );

    for (final (name, first, equal, others)
        in <(String, Widget, Widget, List<Widget>)>[
          (
            'chart',
            chart([1, 2, 3]),
            chart([1, 2, 3]),
            [
              chart([1, 2, 4]),
              chart([1, 2, 4], maxX: 4),
            ],
          ),
          (
            'gauge',
            gauge(34),
            gauge(34),
            [gauge(35), gauge(35, kind: StatusKind.warning)],
          ),
        ]) {
      testWidgets('$name: only for other data', (tester) async {
        final type = first.runtimeType;
        await tester.pumpWidget(testComponent(first));
        var painter = painterOf(tester, type);
        await tester.pumpWidget(testComponent(equal));
        final again = painterOf(tester, type);
        expect(again, isNot(same(painter)));
        expect(again.shouldRepaint(painter), isFalse);
        painter = again;
        for (final other in others) {
          await tester.pumpWidget(testComponent(other));
          final next = painterOf(tester, type);
          expect(next.shouldRepaint(painter), isTrue);
          painter = next;
        }
        expect(layerOf(tester, type).isRepaintBoundary, isTrue);
      });
    }
  });

  testWidgets('Keep builds again only for another value or theme', (
    tester,
  ) async {
    var builds = 0;
    Widget keep(Object value, {Brightness brightness = Brightness.dark}) =>
        testComponent(
          Keep(
            value: value,
            builder: (context, value) {
              builds++;
              return ColoredBox(
                color: context.colors.surface,
                child: Text('$value'),
              );
            },
          ),
          brightness: brightness,
        );
    await tester.pumpWidget(keep([(1, 'a')]));
    await tester.pumpWidget(keep([(1, 'a')]));
    expect(builds, 1);
    await tester.pumpWidget(keep([(1, 'b')]));
    expect(find.text('[(1, b)]'), findsOneWidget);
    await tester.pumpWidget(keep([(1, 'b')], brightness: Brightness.light));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ColoredBox>(
            find
                .ancestor(
                  of: find.text('[(1, b)]'),
                  matching: find.byType(ColoredBox),
                )
                .first,
          )
          .color,
      AppColors.light.surface,
    );
  });

  testWidgets('a long list builds only what is near the screen', (
    tester,
  ) async {
    for (final size in [portrait, landscape]) {
      final counts = [0];
      setScreen(tester, size);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        testApp(
          AppPage(
            builder: (context, padding) => AppPageList(
              padding: padding,
              itemCount: 200,
              itemBuilder: (context, index) => _Counter(
                counts,
                child: SizedBox(height: 100, child: Text('$index')),
              ),
            ),
          ),
        ),
      );
      expect(counts[0], lessThan(30));
      expect(find.text('0'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('199'),
        2000,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('199'), findsOneWidget);
    }
  });

  testWidgets('a log builds only the lines near the box', (tester) async {
    setScreen(tester, portrait);
    await tester.pumpWidget(
      testComponent(LogBox(lines: [for (var i = 0; i < 200; i++) 'line $i'])),
    );
    // Scrolled to the newest line.
    expect(find.text('line 199'), findsOneWidget);
    expect(find.text('line 0', skipOffstage: false), findsNothing);
    expect(
      find.textContaining('line ', skipOffstage: false).evaluate().length,
      lessThan(60),
    );
    expect(tester.getSize(find.byType(LogBox)).height, AppSizes.logMaxHeight);
  });
}
