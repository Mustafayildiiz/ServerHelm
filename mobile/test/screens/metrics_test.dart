import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/format.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

const _call = 'GET /servers/s1/metrics';

void main() {
  /// Points that end now: [ages] in minutes, with [build] for each.
  List<Map<String, Object?>> points(
    WidgetTester tester,
    List<int> ages, [
    Map<String, Object?> Function(DateTime time, int index)? build,
  ]) => [
    for (final (index, age) in ages.indexed)
      (build ?? (time, _) => pointJson(time))(
        tester.binding.clock.now().subtract(Duration(minutes: age)),
        index,
      ),
  ];

  Future<TestApp> startWith(
    WidgetTester tester,
    ServerHttp http, {
    Size size = portrait,
  }) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
      size: size,
    );
    // The overview has loaded a part of the same.
    http.requests.clear();
    await app.go(AppRoutes.metrics('s1'));
    return app;
  }

  ServerHttp withPoints(
    List<Map<String, Object?>> points, {
    int bucketSeconds = 300,
  }) =>
      ServerHttp(servers: [serverJson('s1')])
        ..metrics = metricsJson(points, bucketSeconds: bucketSeconds);

  List<String?> ranges(ServerHttp http) => [
    for (final request in http.requests)
      if (request.call == _call) request.uri.queryParameters['range'],
  ];

  Map<String, MetricCard> cards(WidgetTester tester) => {
    for (final card in tester.widgetList<MetricCard>(find.byType(MetricCard)))
      card.label: card,
  };

  testWidgets('starts with 24 hours and loads every range', (tester) async {
    final http = withPoints(points(tester, [10, 5, 0]));
    final app = await startWith(tester, http);
    expect(find.text(Strings.titleMetrics), findsOneWidget);
    expect(ranges(http), ['24h']);
    await app.tap('1 sa');
    await app.tap('7 gün');
    await app.tap('24 sa');
    expect(ranges(http), ['24h', '1h', '7d', '24h']);
  });

  testWidgets('shows the last value of each metric', (tester) async {
    await startWith(
      tester,
      withPoints(
        points(
          tester,
          [5, 0],
          (time, index) => pointJson(
            time,
            cpu: index == 0 ? 90 : 34.4,
            mem: 61,
            disk: 72,
            temperature: 53.6,
          ),
        ),
      ),
    );
    expect(
      {
        for (final MapEntry(:key, :value) in cards(tester).entries)
          key: value.value,
      },
      {'CPU': '%34', 'RAM': '%61', 'Disk': '%72', 'Sıcaklık': '54 °C'},
    );
    expect(cards(tester).keys, ['CPU', 'RAM', 'Disk', 'Sıcaklık']);
  });

  testWidgets('without a temperature there is no card for it', (tester) async {
    final http = withPoints(
      points(tester, [5, 0], (time, _) => pointJson(time, temperature: null)),
    );
    final app = await startWith(tester, http);
    expect(cards(tester).keys, ['CPU', 'RAM', 'Disk']);

    // One value is enough. The last one is missing, and no other is given instead.
    http.metrics = metricsJson(
      points(tester, [
        5,
        0,
      ], (time, index) => pointJson(time, temperature: index == 0 ? 50 : null)),
    );
    await app.tap('1 sa');
    expect(cards(tester)['Sıcaklık']!.value, '-');
    expect(cards(tester)['Sıcaklık']!.chart.warning, isFalse);
  });

  testWidgets('the line is cut where data is missing', (tester) async {
    await startWith(
      tester,
      withPoints([
        ...points(tester, [60, 55, 45, 30]),
        // Exactly two buckets apart is still a line, more is not.
        ...points(tester, [
          25,
          20,
        ], (time, _) => pointJson(time, temperature: null)),
        ...points(tester, [15]),
      ]),
    );
    List<int> lines(String metric) {
      final chart = cards(tester)[metric]!.chart;
      return [
        for (final segment in chartSegments(chart.points, maxGap: chart.maxGap))
          segment.length,
      ];
    }

    expect(lines('CPU'), [3, 4]);
    expect(lines('Sıcaklık'), [3, 1, 1]);
  });

  testWidgets(
    'the axis covers the whole range, also what is missing at its end',
    (tester) async {
      final http = withPoints(points(tester, [300, 295]));
      final app = await startWith(tester, http);
      final now = app.now;

      void expectAxis(Duration length, String Function(DateTime time) format) {
        final chart = cards(tester)['CPU']!.chart;
        expect(chart.maxX! - chart.minX!, length.inMilliseconds);
        expect(chart.maxX, closeTo(now.millisecondsSinceEpoch, 5000));
        final end = DateTime.fromMillisecondsSinceEpoch(chart.maxX!.round());
        expect(chart.axisLabels, [
          for (final part in [3, 2, 1, 0])
            format(end.subtract(length ~/ 3 * part)),
        ]);
      }

      expectAxis(const Duration(hours: 24), formatClock);
      await app.tap('1 sa');
      expectAxis(const Duration(hours: 1), formatClock);
      await app.tap('7 gün');
      expectAxis(const Duration(days: 7), formatDay);
    },
  );

  testWidgets('percentages have a fixed axis, the temperature its own', (
    tester,
  ) async {
    await startWith(
      tester,
      withPoints(
        points(tester, [
          5,
          0,
        ], (time, index) => pointJson(time, temperature: 40 + 20 * index)),
      ),
    );
    for (final label in ['CPU', 'RAM', 'Disk']) {
      final chart = cards(tester)[label]!.chart;
      expect((chart.minY, chart.maxY), (0, 100));
    }
    final chart = cards(tester)['Sıcaklık']!.chart;
    expect((chart.minY, chart.maxY), (35, 65));
  });

  for (final (percent, celsius, warns) in [
    (79.9, 74.9, false),
    (80, 75, true),
  ]) {
    testWidgets('$percent % and $celsius °C: warning is $warns', (
      tester,
    ) async {
      await startWith(
        tester,
        withPoints(
          points(
            tester,
            [5, 0],
            (time, index) => index == 0
                // Only the last value counts.
                ? pointJson(time, cpu: 99, mem: 1, disk: 99, temperature: 99)
                : pointJson(
                    time,
                    cpu: percent,
                    mem: percent,
                    disk: percent,
                    temperature: celsius,
                  ),
          ),
        ),
      );
      expect([
        for (final card in cards(tester).values) card.chart.warning,
      ], List.filled(4, warns));
    });
  }

  testWidgets('a screen reader hears the range, the value and the peak', (
    tester,
  ) async {
    final http = withPoints(
      points(
        tester,
        [5, 0],
        (time, index) => pointJson(
          time,
          cpu: 34,
          cpuMax: index == 0 ? 92 : 40,
          temperature: index == 0 ? 60 : 54,
        ),
      ),
    );
    final app = await startWith(tester, http);
    expect(
      find.bySemanticsLabel(
        'CPU, son 24 saat, şu an yüzde 34, en yüksek yüzde 92',
      ),
      findsOneWidget,
    );
    await app.tap('7 gün');
    expect(
      cards(tester)['Sıcaklık']!.chart.semanticLabel,
      'Sıcaklık, son 7 gün, şu an 54 derece, en yüksek 60 derece',
    );
  });

  testWidgets('landscape shows all four at once, two in a row', (tester) async {
    await startWith(
      tester,
      withPoints(points(tester, [5, 0])),
      size: landscape,
    );
    Rect card(String label) =>
        tester.getRect(find.widgetWithText(MetricCard, label));
    expect(card('CPU').left, card('Disk').left);
    expect(card('RAM').left, card('Sıcaklık').left);
    expect(card('CPU').top, card('RAM').top);
    expect(card('Disk').top, card('Sıcaklık').top);
    expect(card('RAM').left, greaterThan(card('CPU').right));
    expect(card('CPU').height, 128);
    expect(card('Disk').bottom, lessThanOrEqualTo(360 - 16));
    // The range is in the header row.
    expect(tester.getRect(find.text('24 sa')).bottom, lessThan(56));
  });

  testWidgets('a refresh with the same values draws no chart again', (
    tester,
  ) async {
    // The axis moves on with every step of the points, here once per hour.
    final http = ServerHttp()
      ..metrics = metricsJson(points(tester, [5, 0]), bucketSeconds: 3600);
    final app = await startWith(tester, http);
    await app.tap('1 sa');
    CustomPainter painter() => tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(LineChart).first,
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    final before = painter();
    http.requests.clear();
    await tester.pump(const Duration(seconds: 30));
    await app.settle();
    expect(http.count(_call), 1);
    expect(painter().shouldRepaint(before), isFalse);
  });

  testWidgets('no data yet', (tester) async {
    final app = await startWith(tester, withPoints([]));
    expect(find.text(Strings.noMetrics), findsOneWidget);
    expect(find.text(Strings.noMetricsText), findsOneWidget);
    // Another range may have some.
    expect(find.text('7 gün'), findsOneWidget);
    await app.back();
    expect(app.path, AppRoutes.server('s1'));
  });

  testWidgets('loading, then an error with another try', (tester) async {
    final answer = Completer<void>();
    final http = withPoints(points(tester, [0]))
      ..on[_call] = (request) async {
        await answer.future;
        return noConnection(request);
      };
    final app = await startWith(tester, http);
    expect(find.text(Strings.loading), findsOneWidget);
    expect(find.text('24 sa'), findsOneWidget);
    answer.complete();
    await app.settle();
    expect(find.text('Metrikler yüklenemedi'), findsOneWidget);
    expect(find.text(Strings.errorNetwork), findsOneWidget);
    http.on.clear();
    await app.tap(Strings.retry);
    expect(find.byType(MetricCard), findsNWidgets(4));
  });

  testWidgets('a late answer for another range is not shown', (tester) async {
    final slow = Completer<void>();
    final http = withPoints(points(tester, [0]));
    final app = await startWith(tester, http);
    http.on[_call] = (request) async {
      if (request.uri.queryParameters['range'] == '7d') await slow.future;
      return jsonAnswer(
        200,
        metricsJson([
          pointJson(
            app.now,
            cpu: request.uri.queryParameters['range'] == '7d' ? 77 : 11,
          ),
        ]),
      );
    };
    await tester.tap(find.text('7 gün'));
    await tester.pump();
    await tester.tap(find.text('1 sa'));
    await tester.pump();
    slow.complete();
    await app.settle();
    expect(cards(tester)['CPU']!.value, '%11');
  });

  testWidgets('only the hour is loaded again every 30 seconds', (tester) async {
    final http = withPoints(points(tester, [0]));
    final app = await startWith(tester, http);
    await tester.pump(const Duration(minutes: 5));
    await app.settle();
    expect(http.count(_call), 1);

    await app.tap('1 sa');
    http.requests.clear();
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    await app.settle();
    expect(ranges(http), ['1h', '1h']);

    await app.tap('7 gün');
    http.requests.clear();
    await tester.pump(const Duration(minutes: 5));
    expect(http.count(_call), 0);
    await app.sleep(const Duration(minutes: 5));
    await app.settle();
    expect(ranges(http), ['7d']);
  });

  testWidgets('a server that is gone leads to the list', (tester) async {
    final http = withPoints([])
      ..on[_call] = (_) => errorAnswer(404, 'not_found');
    final app = await startWith(tester, http);
    expect(app.path, AppRoutes.servers);
    expect(find.text(Strings.errorNoAccess), findsOneWidget);
  });
}
