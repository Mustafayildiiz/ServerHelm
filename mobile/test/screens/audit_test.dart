import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/format.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/history_scenes.dart';
import '../support/server_http.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

const _call = 'GET /servers/s1/audit-logs';
const _membersCall = 'GET /servers/s1/members';

/// 16. Audit log.
void main() {
  Map<String, Object?> server({bool managesMembers = true}) => serverJson(
    's1',
    values: {
      'capabilities': [
        'server.view',
        'audit.read',
        if (managesMembers) 'member.manage',
      ],
    },
  );

  ServerHttp withLogs(
    List<Map<String, Object?>> logs, {
    bool managesMembers = true,
  }) => ServerHttp(
    servers: [server(managesMembers: managesMembers)],
    members: [
      memberJson('m1', name: 'Emre Tiryaki'),
      memberJson('m2', name: 'Akif Güneş', role: 'viewer'),
    ],
  )..auditLogs = logs;

  Future<TestApp> startWith(
    WidgetTester tester,
    ServerHttp http, {
    Size size = portrait,
  }) => openWith(tester, size, http, AppRoutes.audit('s1'));

  List<Map<String, String>> queries(ServerHttp http) => [
    for (final request in http.requests)
      if (request.call == _call) request.uri.queryParameters,
  ];

  /// Headings and sentences from top to bottom, as far as they are built.
  List<String> content(WidgetTester tester) {
    final found = [
      for (final element in find.byType(SectionHeader).evaluate())
        (
          tester.getTopLeft(find.byElementPredicate((it) => it == element)).dy,
          (element.widget as SectionHeader).text,
        ),
      for (final element in find.byType(AuditRow).evaluate())
        (
          tester.getTopLeft(find.byElementPredicate((it) => it == element)).dy,
          (element.widget as AuditRow).sentence,
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, text) in found) text];
  }

  /// A log about a server with this [name], so that the rows differ.
  Map<String, Object?> created(String name, DateTime time) => auditJson(
    name,
    action: 'server.created',
    result: 'success',
    metadata: {'name': name},
    time: time,
  );
  String sentence(String name) => 'Emre, sunucuyu ekledi: $name';

  /// [count] logs of today, newest first.
  List<Map<String, Object?>> many(WidgetTester tester, int count) => [
    for (var i = 0; i < count; i++)
      created('$i', tester.binding.clock.now().subtract(Duration(seconds: i))),
  ];

  Future<void> pull(WidgetTester tester, TestApp app) async {
    await tester.fling(find.byType(AppPageList), const Offset(0, 400), 1000);
    await app.settle();
  }

  group('the list', () {
    testWidgets('has one heading for every day', (tester) async {
      final now = tester.binding.clock.now().toLocal();
      DateTime day(int ago, int hour) =>
          DateTime(now.year, now.month, now.day - ago, hour);
      final http = withLogs([
        created('a', day(0, 0)),
        created('b', day(0, 0)),
        created('c', day(1, 23)),
        created('d', day(1, 1)),
        created('e', day(5, 12)),
      ]);
      await startWith(tester, http, size: const Size(360, 1600));
      expect(content(tester), [
        'Bugün',
        sentence('a'),
        sentence('b'),
        'Dün',
        sentence('c'),
        sentence('d'),
        formatDayHeading(day(5, 12), now),
        sentence('e'),
      ]);
      expect(find.text('23:00'), findsOneWidget);

      // The rows of a day are one card.
      Rect row(String name) => tester.getRect(
        find.ancestor(
          of: find.text(sentence(name)),
          matching: find.byType(ListGroupRow),
        ),
      );
      expect(row('b').top, row('a').bottom);
      expect(row('c').top, greaterThan(row('b').bottom + 32));
      final corners = [
        for (final row in tester.widgetList<ListGroupRow>(
          find.byType(ListGroupRow),
        ))
          (row.isFirst, row.isLast),
      ];
      expect(corners, [
        (true, false),
        (false, true),
        (true, false),
        (false, true),
        (true, true),
      ]);
    });

    testWidgets('shows who, what, when and the result', (tester) async {
      final time = tester.binding.clock.now();
      final http = withLogs([
        auditJson('l1', time: time),
        auditJson(
          'l2',
          actor: null,
          action: 'server.teleported',
          result: 'success',
          metadata: const {},
          time: time,
          values: const {'target_type': null, 'target_id': null},
        ),
        auditJson(
          'l3',
          action: 'command.finished',
          result: 'failed',
          metadata: const {
            'service_name': 'jellyfin',
            'action': 'restart',
            'status': 'timeout',
          },
          time: time,
        ),
      ]);
      await startWith(tester, http, size: const Size(360, 1200));
      expect(
        [
          for (final row in tester.widgetList<AuditRow>(find.byType(AuditRow)))
            (row.actorName, row.sentence, row.detail, row.badge.label),
        ],
        [
          (
            'Emre',
            'Emre, jellyfin servisini durdurmayı denedi',
            formatClock(time),
            'Reddedildi (403)',
          ),
          (null, 'Sistem, bir işlem yaptı', formatClock(time), 'Başarılı'),
          (
            'Emre',
            'jellyfin için Yeniden başlat komutu tamamlanamadı: Zaman aşımı',
            formatClock(time),
            'Başarısız',
          ),
        ],
      );
      expect(
        find.descendant(
          of: find.byType(LeadingCircle),
          matching: find.byIcon(AppIcons.hardDrives),
        ),
        findsOneWidget,
      );
    });

    testWidgets('builds only what is near the screen', (tester) async {
      final http = withLogs(many(tester, 50));
      await startWith(tester, http);
      expect(find.byType(AuditRow).evaluate().length, inInclusiveRange(4, 15));
    });

    testWidgets('loads page after page up to the end', (tester) async {
      final http = withLogs(many(tester, 120));
      final app = await startWith(tester, http);
      expect([for (final query in queries(http)) query['cursor']], [null]);
      await app.scrollToEnd();
      expect(
        [for (final query in queries(http)) query['cursor']],
        [null, '50', '100'],
      );
      expect(content(tester).last, sentence('119'));
      expect(find.byType(LoadMore), findsNothing);
      // Three pages of the same day.
      expect(content(tester), isNot(contains('Bugün')));
      expect(
        tester.getRect(find.byType(AuditRow).last).bottom,
        lessThan(tester.getRect(find.byType(GlassTabBar)).top),
      );
      await app.scrollToEnd();
      expect(http.count(_call), 3);
    });

    testWidgets('a next page builds no loaded row again', (tester) async {
      final next = Completer<void>();
      final http = withLogs(many(tester, 60));
      await startWith(tester, http);
      http.on[_call] = (request) async {
        await next.future;
        http.on.remove(_call);
        return http.answer(request);
      };
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(AppPageList),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      while (find.byType(LoadMore).evaluate().isEmpty) {
        position.jumpTo(position.pixels + 300);
        await tester.pump();
      }
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      expect(http.count(_call), 2);

      final shown = find
          .byType(AuditRow, skipOffstage: false)
          .evaluate()
          .toSet();
      final rebuilt = <Element>[];
      debugOnRebuildDirtyWidget = (element, _) => rebuilt.add(element);
      try {
        next.complete();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 1));
        }
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      expect(find.byType(LoadMore), findsNothing);
      expect(rebuilt, isNotEmpty);
      // Only the row that was the last one so far: it loses its corners.
      expect(shown.length, greaterThan(3));
      expect(rebuilt.where(shown.contains).length, lessThan(2));
    });

    testWidgets('a next page that fails has another try', (tester) async {
      final http = withLogs(many(tester, 60));
      final app = await startWith(tester, http);
      http.on[_call] = noConnection;
      await app.scrollToEnd();
      expect(find.text(Strings.auditFailed), findsOneWidget);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(find.byType(AuditRow), findsWidgets);
      final asked = http.count(_call);
      await tester.pump(const Duration(minutes: 1));
      expect(http.count(_call), asked);

      http.on.clear();
      await app.tap(Strings.retry);
      await app.scrollToEnd();
      expect(content(tester).last, sentence('59'));
    });

    testWidgets('is loaded again only by hand and on the return', (
      tester,
    ) async {
      final http = withLogs(many(tester, 3));
      final app = await startWith(tester, http);
      await tester.pump(const Duration(minutes: 5));
      expect(http.count(_call), 1);

      http.auditLogs = [created('new', app.now), ...http.auditLogs];
      await pull(tester, app);
      expect(http.count(_call), 2);
      expect(content(tester)[1], sentence('new'));

      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(http.count(_call), 3);
    });

    testWidgets('landscape: the search is in the header row', (tester) async {
      await startWith(tester, withLogs(many(tester, 3)), size: landscape);
      expect(tester.getRect(find.byType(AppSearchBar)).bottom, lessThan(57));
      final rows = find.byType(ListGroupRow);
      expect(tester.getRect(rows.first).width, greaterThan(600));
      expect(
        tester.getTopLeft(rows.at(1)).dx,
        tester.getTopLeft(rows.first).dx,
      );
    });
  });

  group('states', () {
    testWidgets('empty', (tester) async {
      await startWith(tester, withLogs([]));
      expect(find.text('Kayıt yok'), findsOneWidget);
      expect(
        find.text('Filtreyi veya tarih aralığını değiştir.'),
        findsOneWidget,
      );
      expect(find.text(Strings.filterDenied), findsOneWidget);
    });

    testWidgets('loading, then an error with another try', (tester) async {
      final answer = Completer<void>();
      final http = withLogs(many(tester, 1))
        ..on[_call] = (request) async {
          await answer.future;
          return noConnection(request);
        };
      final app = await startWith(tester, http);
      expect(find.text(Strings.loading), findsWidgets);
      answer.complete();
      await app.settle();
      expect(find.text('Denetim kaydı yüklenemedi'), findsOneWidget);
      http.on.clear();
      await app.tap(Strings.retry);
      expect(find.byType(AuditRow), findsOneWidget);
    });

    for (final (name, id) in [('operator', operatorId), ('viewer', viewerId)]) {
      testWidgets('a link opened by the $name shows the 403', (tester) async {
        final app = await openAs(
          tester,
          portrait,
          AppRoutes.audit(homeServer),
          userId: id,
        );
        expect(find.text(Strings.auditFailed), findsOneWidget);
        expect(find.text(Strings.errorForbidden), findsOneWidget);
        expect(find.byType(AuditRow), findsNothing);
        await app.back();
        expect(app.path, AppRoutes.server(homeServer));
      });
    }

    for (final (name, reload)
        in <(String, Future<void> Function(WidgetTester, TestApp))>[
          (
            'on the return',
            (tester, app) async {
              await app.sleep(const Duration(minutes: 1));
              await app.settle();
            },
          ),
          ('when pulled', (tester, app) => pull(tester, app)),
          ('with the next page', (tester, app) => app.scrollToEnd()),
        ]) {
      testWidgets('a lost permission takes the rows away, $name', (
        tester,
      ) async {
        final http = withLogs(many(tester, 60));
        final app = await startWith(tester, http);
        http.on[_call] = (_) =>
            errorAnswer(403, 'forbidden', message: 'Yetki yok');
        await reload(tester, app);
        expect(find.byType(AuditRow), findsNothing);
        expect(find.text('Yetki yok'), findsOneWidget);
        expect(app.path, AppRoutes.audit('s1'));

        http.on.clear();
        await app.tap(Strings.retry);
        expect(find.byType(AuditRow), findsWidgets);
      });

      testWidgets('a server that is gone leads to the list, $name', (
        tester,
      ) async {
        final http = withLogs(many(tester, 60));
        final app = await startWith(tester, http);
        http.on[_call] = (_) => errorAnswer(404, 'not_found');
        await reload(tester, app);
        expect(app.path, AppRoutes.servers);
        expect(find.text(Strings.errorNoAccess), findsOneWidget);
      });
    }
  });

  group('filters', () {
    testWidgets('the chips ask for a result, and none for "failed"', (
      tester,
    ) async {
      final http = withLogs([]);
      final app = await startWith(tester, http);
      expect(
        [
          for (final chip in tester.widgetList<AppFilterChip>(
            find.byType(AppFilterChip),
          ))
            (chip.label, chip.selected),
        ],
        [('Tümü', true), ('Başarılı', false), ('Reddedilen', false)],
      );
      await app.tapChip('Başarılı');
      await app.tapChip('Reddedilen');
      expect(
        [for (final query in queries(http)) query['result']],
        [null, 'success', 'denied'],
      );
      // The dot is only about the sheet.
      expect(find.bySemanticsLabel(Strings.filterActive), findsNothing);
    });

    testWidgets('the search waits for the end of the word', (tester) async {
      final http = withLogs([]);
      final app = await startWith(tester, http);
      final field = find.byType(TextField);
      expect(
        tester.getSemantics(find.byType(EditableText)),
        isSemantics(label: 'Kullanıcı veya hedef ara', isTextField: true),
      );
      await tester.enterText(field, 'je');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(field, ' jelly ');
      await tester.pump(const Duration(milliseconds: 200));
      expect(http.count(_call), 1);
      await tester.pump(const Duration(milliseconds: 200));
      await app.settle();
      expect([for (final query in queries(http)) query['q']], [null, 'jelly']);

      // Together with the other filters, and gone when the field is empty again.
      await app.tapChip('Reddedilen');
      expect(queries(http).last, {'q': 'jelly', 'result': 'denied'});
      await tester.enterText(field, '');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await app.settle();
      expect(queries(http).last, {'result': 'denied'});
    });

    testWidgets('a late answer for an old search is not shown', (tester) async {
      final slow = Completer<void>();
      final http = withLogs([]);
      final app = await startWith(tester, http);
      http.on[_call] = (request) async {
        final text = request.uri.queryParameters['q'];
        if (text == 'slow') await slow.future;
        return jsonAnswer(200, {
          'items': [created('$text', app.now)],
          'next_cursor': null,
        });
      };
      for (final text in ['slow', 'quick']) {
        await tester.enterText(find.byType(TextField), text);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
      }
      slow.complete();
      await app.settle();
      expect(content(tester), ['Bugün', sentence('quick')]);
    });

    testWidgets('the search and its text stay when the phone is turned', (
      tester,
    ) async {
      final app = await startWith(tester, withLogs(many(tester, 3)));
      await tester.enterText(find.byType(TextField), 'emre');
      await app.settle();
      setScreen(tester, landscape);
      await app.settle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'emre',
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
    });
  });

  group('the filter sheet', () {
    final apply = find.widgetWithText(AppButton, 'Uygula');

    String? dateOf(WidgetTester tester, String label) =>
        tester.widget<SettingRow>(find.widgetWithText(SettingRow, label)).value;

    /// Opens the screen in the middle of a month.
    Future<TestApp> startOnThe20th(WidgetTester tester, ServerHttp http) async {
      final app = await startWith(tester, http);
      final now = app.now.toLocal();
      await app.sleep(DateTime(now.year, now.month, 20, 12).difference(now));
      await app.settle();
      http.requests.clear();
      return app;
    }

    DateTime day(TestApp app, int day) {
      final now = app.now.toLocal();
      return DateTime(now.year, now.month, day);
    }

    testWidgets('sends whole days, with the end one day later', (tester) async {
      final http = withLogs([]);
      final app = await startOnThe20th(tester, http);
      await app.openFilter();
      expect(dateOf(tester, 'Başlangıç'), isNull);
      await app.pickDay('Başlangıç', day(app, 3));
      await app.pickDay('Bitiş', day(app, 14));
      expect(dateOf(tester, 'Başlangıç'), formatDay(day(app, 3)));
      expect(dateOf(tester, 'Bitiş'), formatDay(day(app, 14)));
      await app.tapChip('Akif Güneş');
      // Nothing counts before "Uygula".
      expect(http.count(_call), 0);

      await tester.tap(apply);
      await app.settle();
      expect(find.byType(GlassSheet), findsNothing);
      expect(queries(http), [
        {
          'user_id': 'm2',
          'from': day(app, 3).toUtc().toIso8601String(),
          'to': day(app, 15).toUtc().toIso8601String(),
        },
      ]);
      expect(find.bySemanticsLabel(Strings.filterActive), findsOneWidget);
    });

    testWidgets('the last day of a month and one date alone', (tester) async {
      final http = withLogs([]);
      final app = await startWith(tester, http);
      final now = app.now.toLocal();
      await app.sleep(DateTime(now.year, now.month + 1, 0, 12).difference(now));
      await app.settle();
      await app.openFilter();
      await app.pickToday('Bitiş');
      await tester.tap(apply);
      await app.settle();
      expect(queries(http).last, {
        'to': DateTime(now.year, now.month + 1).toUtc().toIso8601String(),
      });
    });

    testWidgets('a start after the end moves the end, and the other way', (
      tester,
    ) async {
      final app = await startOnThe20th(tester, withLogs([]));
      await app.openFilter();
      await app.pickDay('Bitiş', day(app, 5));
      await app.pickDay('Başlangıç', day(app, 9));
      expect(dateOf(tester, 'Başlangıç'), formatDay(day(app, 9)));
      expect(dateOf(tester, 'Bitiş'), formatDay(day(app, 9)));
      await app.pickDay('Bitiş', day(app, 2));
      expect(dateOf(tester, 'Başlangıç'), formatDay(day(app, 2)));
      expect(dateOf(tester, 'Bitiş'), formatDay(day(app, 2)));
    });

    testWidgets('no day after today, and "Vazgeç" changes nothing', (
      tester,
    ) async {
      final app = await startOnThe20th(tester, withLogs([]));
      await app.openFilter();
      await app.tap('Başlangıç');
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.lastDate, day(app, 20));
      expect(find.byType(BackdropFilter), findsNothing);
      await app.tap('Vazgeç');
      expect(dateOf(tester, 'Başlangıç'), isNull);
      expect(find.byType(GlassSheet), findsOneWidget);
    });

    testWidgets('closing keeps the filter and "Temizle" removes it', (
      tester,
    ) async {
      final http = withLogs([]);
      final app = await startWith(tester, http);
      await app.tapChip('Reddedilen');
      await app.openFilter();
      await app.tapChip('Emre Tiryaki');
      await tester.tap(apply);
      await app.settle();
      expect(queries(http).last, {'result': 'denied', 'user_id': 'm1'});

      http.requests.clear();
      await app.openFilter();
      expect(app.chipIsSelected('Emre Tiryaki'), isTrue);
      await app.tapChip('Akif Güneş');
      await app.back();
      expect(http.count(_call), 0);

      await app.openFilter();
      expect(app.chipIsSelected('Emre Tiryaki'), isTrue);
      await app.tap('Temizle');
      expect(queries(http).last, {'result': 'denied'});
      expect(find.bySemanticsLabel(Strings.filterActive), findsNothing);
    });

    testWidgets('without the right to see members there are no names', (
      tester,
    ) async {
      final http = withLogs([], managesMembers: false);
      final app = await startWith(tester, http);
      await app.openFilter();
      expect(find.text('Başlangıç'), findsOneWidget);
      expect(find.text(Strings.filterUser), findsNothing);
      expect(http.count(_membersCall), 0);
    });

    testWidgets('members that could not be loaded are asked for again', (
      tester,
    ) async {
      final http = withLogs([])..on[_membersCall] = noConnection;
      final app = await startWith(tester, http);
      // The list does not depend on them.
      expect(find.text(Strings.noAudit), findsOneWidget);
      await app.openFilter();
      expect(find.text(Strings.membersFailed), findsOneWidget);
      await app.back();
      http.on.clear();
      await app.openFilter();
      expect(find.text('Akif Güneş'), findsOneWidget);
    });

    testWidgets('works on the sample data', (tester) async {
      final app = await openAs(tester, portrait, AppRoutes.audit(homeServer));
      await app.openFilter();
      await app.tapChip(viewerName);
      await tester.tap(apply);
      await app.settle();
      expect(
        [
          for (final row in tester.widgetList<AuditRow>(find.byType(AuditRow)))
            row.actorName,
        ],
        [viewerName],
      );
    });
  });
}
