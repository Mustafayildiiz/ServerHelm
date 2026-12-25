import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/format.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

const _call = 'GET /servers/s1/reports';
final _documented = documentedExample('Report');

/// 15. Reports.
void main() {
  Future<TestApp> startWith(
    WidgetTester tester,
    ServerHttp http, {
    Size size = portrait,
  }) => openWith(tester, size, http, AppRoutes.reports('s1'));

  ServerHttp withReport(Map<String, Object?> report) =>
      ServerHttp(servers: [serverJson('s1')])..report = report;

  List<String?> periods(ServerHttp http) => [
    for (final request in http.requests)
      if (request.call == _call) request.uri.queryParameters['days'],
  ];

  Map<String, (String, String)> cards(WidgetTester tester) => {
    for (final card in tester.widgetList<StatCard>(find.byType(StatCard)))
      card.label: (card.value, card.caption),
  };

  MetricCard chartCard(WidgetTester tester) =>
      tester.widget(find.byType(MetricCard));

  testWidgets('starts with 30 days and loads every period', (tester) async {
    final http = withReport(reportJson(List.filled(30, 1)));
    final app = await startWith(tester, http);
    expect(find.text(Strings.titleReports), findsOneWidget);
    expect(periods(http), ['30']);
    await app.tap('7 gün');
    await app.tap('90 gün');
    expect(periods(http), ['30', '7', '90']);
  });

  testWidgets('shows the numbers of docs/11', (tester) async {
    await startWith(tester, withReport(_documented));
    expect(cards(tester), {
      'Çalışma süresi': ('%99,8', 'Son 30 gün'),
      'Komut sayısı': ('42', '3 reddedildi'),
      'Açılan uyarı': ('7', '6 çözüldü'),
      'Çevrimdışı': ('1,2 sa', 'Toplam süre'),
    });
    expect(chartCard(tester).label, 'Günlük komut sayısı');
    // The total, and not the sum of the days.
    expect(chartCard(tester).value, '42');
  });

  testWidgets('a whole number is an uptime too', (tester) async {
    await startWith(
      tester,
      withReport(reportJson([1], values: {'uptime_pct': 100})),
    );
    expect(cards(tester)['Çalışma süresi']!.$1, '%100,0');
  });

  testWidgets('a server that was never online has no uptime', (tester) async {
    final http = withReport(
      reportJson(
        List.filled(7, 0),
        values: {'uptime_pct': null, 'offline_seconds': 0},
      ),
    );
    await startWith(tester, http);
    expect(cards(tester)['Çalışma süresi'], ('-', 'Henüz veri yok'));
    expect(cards(tester)['Çevrimdışı'], ('0 dk', 'Toplam süre'));
    // The line lies on the axis.
    final chart = chartCard(tester).chart;
    expect((chart.minY, chart.maxY), (0, 1));
    expect(chart.points.map((point) => point.y), everyElement(0));
  });

  for (final (count, places) in [
    (7, [0, 2, 4, 6]),
    (30, [0, 10, 19, 29]),
    (90, [0, 30, 59, 89]),
  ]) {
    testWidgets('$count days: every day has a point and four have a label', (
      tester,
    ) async {
      final counts = [for (var day = 0; day < count; day++) day % 6];
      final end = DateTime.utc(2026, 3, 2, 23, 30);
      await startWith(tester, withReport(reportJson(counts, to: end)));
      final chart = chartCard(tester).chart;
      expect([for (final point in chart.points) point.y], counts);
      expect((chart.minY, chart.maxY), (0, 5));
      // The days of the calendar, whatever the zone of the phone is.
      expect(chart.axisLabels, [
        for (final place in places)
          formatDay(DateTime(2026, 3, 2 - (count - 1 - place))),
      ]);
    });
  }

  testWidgets('a screen reader hears the period, the total and the peak', (
    tester,
  ) async {
    await startWith(
      tester,
      withReport(
        reportJson(
          [0, 4, 9, 1],
          values: {
            'days': 7,
            'commands': {
              'total': 15,
              'succeeded': 15,
              'failed': 0,
              'denied': 0,
            },
          },
        ),
      ),
    );
    expect(
      find.bySemanticsLabel(
        'Günlük komut sayısı, son 7 gün, toplam 15, en yoğun günde 9',
      ),
      findsOneWidget,
    );
  });

  testWidgets('landscape: four cards on the left, the chart on the right', (
    tester,
  ) async {
    await startWith(tester, withReport(_documented), size: landscape);
    Rect card(String label) =>
        tester.getRect(find.widgetWithText(StatCard, label));
    final chart = tester.getRect(find.byType(MetricCard));
    expect(card('Çalışma süresi').top, card('Komut sayısı').top);
    expect(card('Açılan uyarı').top, card('Çevrimdışı').top);
    expect(card('Açılan uyarı').left, card('Çalışma süresi').left);
    expect(chart.left, greaterThan(card('Komut sayısı').right));
    expect(chart.top, card('Çalışma süresi').top);
    expect(card('Açılan uyarı').bottom, lessThanOrEqualTo(360));
    // The period is in the header row.
    expect(tester.getRect(find.text('30 gün')).bottom, lessThan(56));
  });

  testWidgets('a refresh with the same values draws no chart again', (
    tester,
  ) async {
    final http = withReport(_documented);
    final app = await startWith(tester, http);
    CustomPainter painter() => tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(LineChart),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    final before = painter();
    await app.sleep(const Duration(minutes: 5));
    await app.settle();
    expect(http.count(_call), 2);
    expect(painter(), isNot(same(before)));
    expect(painter().shouldRepaint(before), isFalse);

    http.report = reportJson([1, 2, 3]);
    await app.sleep(const Duration(minutes: 5));
    await app.settle();
    expect(painter().shouldRepaint(before), isTrue);
  });

  testWidgets('nothing is loaded again by itself', (tester) async {
    final http = withReport(_documented);
    final app = await startWith(tester, http);
    await tester.pump(const Duration(minutes: 5));
    await app.settle();
    expect(http.count(_call), 1);
  });

  testWidgets('loading, then an error with another try', (tester) async {
    final answer = Completer<void>();
    final http = withReport(_documented)
      ..on[_call] = (request) async {
        await answer.future;
        return noConnection(request);
      };
    final app = await startWith(tester, http);
    expect(find.text(Strings.loading), findsOneWidget);
    expect(find.text('30 gün'), findsOneWidget);
    answer.complete();
    await app.settle();
    expect(find.text('Rapor yüklenemedi'), findsOneWidget);
    expect(find.text(Strings.errorNetwork), findsOneWidget);
    http.on.clear();
    await app.tap(Strings.retry);
    expect(find.byType(StatCard), findsNWidgets(4));
  });

  testWidgets('a late answer for another period is not shown', (tester) async {
    final slow = Completer<void>();
    final http = withReport(_documented);
    final app = await startWith(tester, http);
    http.on[_call] = (request) async {
      final days = int.parse(request.uri.queryParameters['days']!);
      if (days == 90) await slow.future;
      return jsonAnswer(200, reportJson(List.filled(days, 1)));
    };
    await tester.tap(find.text('90 gün'));
    await tester.pump();
    await tester.tap(find.text('7 gün'));
    await tester.pump();
    slow.complete();
    await app.settle();
    expect(cards(tester)['Çalışma süresi']!.$2, 'Son 7 gün');
  });

  for (final (name, id) in [('operator', operatorId), ('viewer', viewerId)]) {
    testWidgets('a link opened by the $name shows the 403', (tester) async {
      final app = await openAs(
        tester,
        portrait,
        AppRoutes.reports(homeServer),
        userId: id,
      );
      expect(find.text(Strings.reportFailed), findsOneWidget);
      expect(find.text(Strings.errorForbidden), findsOneWidget);
      expect(find.byType(StatCard), findsNothing);
      await app.back();
      expect(app.path, AppRoutes.server(homeServer));
    });
  }

  testWidgets('a lost permission hides the numbers', (tester) async {
    final http = withReport(_documented);
    final app = await startWith(tester, http);
    http.on[_call] = (_) => errorAnswer(403, 'forbidden', message: 'Yetki yok');
    await app.sleep(const Duration(minutes: 1));
    await app.settle();
    expect(find.byType(StatCard), findsNothing);
    expect(find.text('Yetki yok'), findsOneWidget);
  });

  testWidgets('a server that is gone leads to the list', (tester) async {
    final http = withReport(_documented)
      ..on[_call] = (_) => errorAnswer(404, 'not_found');
    final app = await startWith(tester, http);
    expect(app.path, AppRoutes.servers);
    expect(find.text(Strings.errorNoAccess), findsOneWidget);
  });
}
