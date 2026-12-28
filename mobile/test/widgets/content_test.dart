import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

void main() {
  const colors = AppColors.dark;

  group('FeedbackState', () {
    testWidgets('loading says so', (tester) async {
      await tester.pumpWidget(testComponent(const FeedbackState.loading()));

      expect(find.text(Strings.loading), findsOneWidget);
      expect(find.byType(AppButton), findsNothing);
    });

    testWidgets('empty offers its action only when there is one', (
      tester,
    ) async {
      var added = 0;
      await tester.pumpWidget(
        testComponent(
          FeedbackState.empty(
            icon: AppIcons.hardDrives,
            title: 'Henüz sunucu yok',
            message: 'İlk sunucunu ekle.',
            actionLabel: 'Sunucu ekle',
            onAction: () => added++,
          ),
        ),
      );
      await tester.tap(find.text('Sunucu ekle'));
      expect(added, 1);

      await tester.pumpWidget(
        testComponent(
          const FeedbackState.empty(
            icon: AppIcons.bell,
            title: 'Açık uyarı yok',
          ),
        ),
      );
      expect(find.text('Açık uyarı yok'), findsOneWidget);
      expect(find.byType(AppButton), findsNothing);
    });

    testWidgets('error can be retried', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        testComponent(
          FeedbackState.error(
            title: 'Yüklenemedi',
            message: 'Bağlantını kontrol et.',
            onRetry: () => retries++,
          ),
        ),
      );

      expect(find.byIcon(AppIcons.xCircle), findsOneWidget);
      await tester.tap(find.text(Strings.retry));
      expect(retries, 1);
    });

    testWidgets('all states fill the width', (tester) async {
      setScreen(tester, portrait);
      for (final state in [
        const FeedbackState.loading(),
        const FeedbackState.empty(icon: AppIcons.bell, title: 'Yok'),
      ]) {
        await tester.pumpWidget(testComponent(state));
        expect(tester.getSize(find.byType(FeedbackState)).width, 328);
      }
    });
  });

  group('ServerCard', () {
    const online = StatusBadge(kind: StatusKind.success, label: 'Çevrimiçi');

    testWidgets('shows a missing value as "-"', (tester) async {
      await tester.pumpWidget(
        testComponent(
          const ServerCard(
            name: 'Ev Sunucusu',
            subtitle: '12 gün çalışıyor',
            status: online,
            meters: [('CPU', 34), ('RAM', null)],
          ),
        ),
      );

      expect(find.text('%34'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
      expect(find.byType(Meter), findsNWidgets(2));
    });

    testWidgets('says the status that only an icon shows', (tester) async {
      await tester.pumpWidget(
        testComponent(const ServerCard(name: 'Ev Sunucusu', status: online)),
      );
      expect(find.byIcon(AppIcons.checkCircle), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Çevrimiçi')), findsOneWidget);
      expect(find.text('Çevrimiçi'), findsNothing);
      expect(find.byType(Meter), findsNothing);
    });

    testWidgets('draws the last values of an offline server neutral', (
      tester,
    ) async {
      var opened = 0;
      await tester.pumpWidget(
        testComponent(
          ServerCard(
            name: 'Atölye NAS',
            subtitle: '12 dk önce görüldü',
            status: const StatusBadge(
              kind: StatusKind.neutral,
              label: 'Çevrimdışı',
            ),
            isOffline: true,
            meters: const [('RAM', 95), ('Disk', 40)],
            note: 'Ajan çevrimdışı.',
            onTap: () => opened++,
          ),
        ),
      );

      for (final meter in tester.widgetList<Meter>(find.byType(Meter))) {
        expect(meter.level, MeterLevel.offline);
      }
      await tester.tap(find.text('Ajan çevrimdışı.'));
      expect(opened, 1);
    });

    testWidgets('on the overview: gauges in the colour of the value', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var (opened, edited) = (0, 0);
      await tester.pumpWidget(
        testComponent(
          ServerCard.overview(
            name: 'Ev Sunucusu',
            subtitle: '12 gün çalışıyor',
            status: online,
            meters: const [('CPU', 79), ('RAM', 90), ('Disk', 91)],
            details: const [('Sıcaklık', '54 °C'), (null, '1 açık uyarı')],
            editLabel: Strings.editServerNamed('Ev Sunucusu'),
            onEdit: () => edited++,
            onTap: () => opened++,
          ),
        ),
      );
      expect(find.byType(Meter), findsNothing);
      const colors = AppColors.dark;
      for (final (value, color) in [
        ('%79', colors.accent),
        ('%90', colors.warning),
        ('%91', colors.error),
      ]) {
        expect(
          find
              .ancestor(
                of: find.text(value),
                matching: find.byType(CustomPaint),
              )
              .first,
          paints
            ..arc(color: colors.raised)
            ..arc(color: color),
        );
      }

      // One button for the card and one for the pencil, and nothing else.
      final card = find.bySemanticsLabel(
        'Ev Sunucusu, Çevrimiçi, CPU yüzde 79, RAM yüzde 90, Disk yüzde 91, '
        '12 gün çalışıyor, Sıcaklık 54 °C, 1 açık uyarı',
      );
      final pencil = find.bySemanticsLabel('Ev Sunucusu: Sunucuyu düzenle');
      expect(tester.getSemantics(card).childrenCount, 1);
      expect(tester.getSemantics(pencil), isSemantics(isButton: true));
      await tester.tap(pencil);
      expect((opened, edited), (0, 1));
      await tester.tap(find.text('CPU'));
      expect((opened, edited), (1, 1));
      semantics.dispose();
    });

    testWidgets('on the overview: no value, no arc', (tester) async {
      await tester.pumpWidget(
        testComponent(
          const ServerCard.overview(
            name: 'Ev Sunucusu',
            status: online,
            meters: [('CPU', null)],
          ),
        ),
      );
      expect(
        find
            .ancestor(of: find.text('-'), matching: find.byType(CustomPaint))
            .first,
        paintsExactlyCountTimes(#drawArc, 1),
      );
    });

    testWidgets('the pencil edits and does not open', (tester) async {
      final semantics = tester.ensureSemantics();
      var (opened, edited) = (0, 0);
      await tester.pumpWidget(
        testComponent(
          ServerCard(
            name: 'Ev Sunucusu',
            status: online,
            editLabel: Strings.editServerNamed('Ev Sunucusu'),
            onEdit: () => edited++,
            onTap: () => opened++,
          ),
        ),
      );
      final pencil = find.bySemanticsLabel('Ev Sunucusu: Sunucuyu düzenle');
      expect(tester.getSize(pencil), const Size.square(48));
      await tester.tap(pencil);
      expect((opened, edited), (0, 1));
      semantics.dispose();
    });
  });

  testWidgets('StatCardRow keeps its cards equally high', (tester) async {
    setScreen(tester, portrait);
    await tester.pumpWidget(
      testComponent(
        const StatCardRow(
          cards: [
            StatCard(
              label: 'Çalışma süresi',
              value: '%99,8',
              caption: 'Son 30 gün',
            ),
            StatCard(label: 'Uyarı', value: '3', caption: 'Toplam'),
          ],
        ),
        textScale: 1.3,
      ),
    );

    final sizes = [
      for (final card in find.byType(StatCard).evaluate()) card.size!,
    ];
    expect(sizes, hasLength(2));
    expect(sizes.first, sizes.last);
    // The higher card is only as high as its own content: 16 dp of padding and
    // a few more when the number had to shrink.
    expect(
      tester.getRect(find.byType(StatCard).first).bottom -
          tester.getRect(find.text('Son 30 gün')).bottom,
      inInclusiveRange(16, 24),
    );
  });

  group('ServiceRow', () {
    const badge = StatusBadge(kind: StatusKind.success, label: 'Çalışıyor');

    testWidgets('keeps the button order, whatever order it is given', (
      tester,
    ) async {
      final pressed = <String>[];
      await tester.pumpWidget(
        testComponent(
          ServiceRow(
            name: 'minecraft',
            detail: 'itzg/minecraft-server · 2 GB RAM',
            badge: badge,
            actions: [
              ServiceAction.stop(onPressed: () => pressed.add('stop')),
              ServiceAction.start(onPressed: () => pressed.add('start')),
              ServiceAction.restart(onPressed: () => pressed.add('restart')),
              ServiceAction.log(onPressed: () => pressed.add('log')),
            ],
          ),
        ),
      );

      final buttons = tester.widgetList<AppIconButton>(
        find.byType(AppIconButton),
      );
      expect(buttons.map((button) => button.label), [
        Strings.actionLog,
        Strings.actionStart,
        Strings.actionRestart,
        Strings.actionStop,
      ]);
      for (final button in buttons) {
        await tester.tap(find.bySemanticsLabel(button.label));
      }
      expect(pressed, ['log', 'start', 'restart', 'stop']);
    });

    testWidgets('has no button line without permissions', (tester) async {
      await tester.pumpWidget(
        testComponent(
          const ServiceRow(
            name: 'nextcloud',
            detail: 'nextcloud:29',
            badge: badge,
            statusText: 'Kuyrukta…',
          ),
        ),
      );

      expect(find.byType(AppIconButton), findsNothing);
      expect(find.text('Kuyrukta…'), findsOneWidget);
    });
  });

  testWidgets('a long badge moves below the title', (tester) async {
    setScreen(tester, portrait);
    Future<void> pump(String label, double textScale) => tester.pumpWidget(
      testComponent(
        ServiceRow(
          name: 'minecraft',
          detail: 'itzg/minecraft-server',
          badge: StatusBadge(kind: StatusKind.neutral, label: label),
        ),
        textScale: textScale,
      ),
    );
    bool isBelow() =>
        tester.getTopLeft(find.byType(StatusBadge)).dy >
        tester.getBottomLeft(find.text('minecraft')).dy;

    await pump('Durdu', 1);
    expect(isBelow(), isFalse);
    await pump('Yeniden başlıyor ve bekliyor', 1.3);
    expect(isBelow(), isTrue);
  });

  testWidgets('AlertRow icon follows the severity', (tester) async {
    for (final (kind, icon, color) in [
      (StatusKind.warning, AppIcons.warning, colors.warning),
      (StatusKind.error, AppIcons.xCircle, colors.error),
      (StatusKind.success, AppIcons.checkCircle, colors.success),
    ]) {
      await tester.pumpWidget(
        testComponent(
          AlertRow(
            kind: kind,
            severity: 'Uyarı',
            title: 'CPU %92',
            subtitle: 'Ev Sunucusu',
          ),
        ),
      );
      final element = tester.element(find.byIcon(icon));
      final widget = element.widget as Icon;
      expect(widget.color ?? IconTheme.of(element).color, color);
      expect(widget.semanticLabel, 'Uyarı');
    }
  });

  testWidgets('AlertRow puts its buttons beside the text in landscape', (
    tester,
  ) async {
    for (final (size, beside) in [(portrait, false), (landscape, true)]) {
      setScreen(tester, size);
      await tester.pumpWidget(
        testComponent(
          AlertRow(
            kind: StatusKind.warning,
            severity: 'Uyarı',
            title: 'CPU %92',
            subtitle: 'Ev Sunucusu',
            actions: [
              AppButton.secondary(label: 'Onayla', onPressed: () {}),
              AppButton(label: 'Çöz', onPressed: () {}),
            ],
          ),
        ),
      );
      final button = tester.getRect(find.byType(AppButton).first);
      final text = tester.getRect(find.text('Ev Sunucusu'));
      expect(button.top < text.bottom, beside);
      if (beside) expect(button.width, 96);
    }
  });

  testWidgets('MemberRow shows initials, role and the owner shield', (
    tester,
  ) async {
    await tester.pumpWidget(
      testComponent(
        const ListGroup(
          children: [
            MemberRow(
              name: 'İpek Yılmaz',
              detail: 'ipek@example.com',
              role: 'Sahip',
              isOwner: true,
            ),
          ],
        ),
      ),
    );

    expect(find.text('İY'), findsOneWidget);
    expect(find.text('Sahip'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(RolePill), matching: find.byType(Icon)),
      findsOneWidget,
    );
  });

  group('chart', () {
    test('a line ends at missing values and long gaps', () {
      const points = [
        ChartPoint(0, 10),
        ChartPoint(1, 11),
        ChartPoint(2, null),
        ChartPoint(3, 13),
        ChartPoint(4, 14),
        ChartPoint(9, 19),
      ];

      expect(chartSegments(points, maxGap: 2), [
        [const Offset(0, 10), const Offset(1, 11)],
        [const Offset(3, 13), const Offset(4, 14)],
        [const Offset(9, 19)],
      ]);
      expect(chartSegments(points), hasLength(2));
      expect(chartSegments(const []), isEmpty);
    });

    testWidgets('is announced with its summary and survives no data', (
      tester,
    ) async {
      await tester.pumpWidget(
        testComponent(
          const LineChart(
            points: [],
            axisLabels: ['12:00', '14:00', '16:00', '18:00'],
            semanticLabel: 'CPU, son 6 saat, veri yok',
          ),
        ),
      );

      expect(
        find.bySemanticsLabel('CPU, son 6 saat, veri yok'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('LogBox', () {
    const lines = [
      '14:36:02 INFO started',
      '14:36:05 WARN memory low',
      '14:36:09 ERROR crashed',
    ];

    testWidgets('colours warnings and errors', (tester) async {
      await tester.pumpWidget(testComponent(const LogBox(lines: lines)));

      Color? color(String line) =>
          tester.widget<Text>(find.text(line)).style!.color;
      expect(color(lines[0]), colors.textSecondary);
      expect(color(lines[1]), colors.warning);
      expect(color(lines[2]), colors.error);
    });

    testWidgets('starts at the end of a long log', (tester) async {
      await tester.pumpWidget(
        testComponent(LogBox(lines: [for (var i = 0; i < 200; i++) 'line $i'])),
      );

      final box = tester.getRect(find.byType(LogBox));
      expect(box.height, 320);
      expect(box.overlaps(tester.getRect(find.text('line 199'))), isTrue);
      // Older lines come with the scroll.
      expect(find.text('line 0'), findsNothing);
      await tester.drag(find.byType(LogBox), const Offset(0, 9000));
      await tester.pumpAndSettle();
      expect(box.overlaps(tester.getRect(find.text('line 0'))), isTrue);
    });

    group('copies', () {
      String? copied;

      Future<void> start(WidgetTester tester, List<String> lines) async {
        copied = null;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.pumpWidget(testComponent(LogBox(lines: lines)));
        await tester.pumpAndSettle();
      }

      Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      Future<void> select(WidgetTester tester, Offset from, Offset to) async {
        final drag = await tester.startGesture(
          from,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        await drag.moveTo(to);
        await tester.pump();
        await drag.up();
        await tester.pump();
      }

      testWidgets('selected lines with line breaks', (tester) async {
        await start(tester, lines);
        await select(
          tester,
          tester.getTopLeft(find.text(lines.first)) + const Offset(1, 4),
          tester.getBottomRight(find.text(lines.last)) + const Offset(4, -2),
        );
        await press(tester, LogicalKeyboardKey.keyC);
        expect(copied, lines.join('\n'));
      });

      testWidgets('everything, also lines that were never visible', (
        tester,
      ) async {
        final long = [for (var i = 0; i < 200; i++) 'line $i'];
        await start(tester, long);
        await select(
          tester,
          tester.getTopLeft(find.text('line 198')) + const Offset(1, 4),
          tester.getTopLeft(find.text('line 198')) + const Offset(30, 4),
        );
        await press(tester, LogicalKeyboardKey.keyA);
        await tester.drag(find.byType(LogBox), const Offset(0, 2000));
        await tester.pumpAndSettle();
        await press(tester, LogicalKeyboardKey.keyC);
        expect(copied, long.join('\n'));

        // A new selection counts again.
        await tester.drag(find.byType(LogBox), const Offset(0, -9000));
        await tester.pumpAndSettle();
        await select(
          tester,
          tester.getTopLeft(find.text('line 198')) + const Offset(1, 4),
          tester.getBottomRight(find.text('line 199')) + const Offset(4, -2),
        );
        await press(tester, LogicalKeyboardKey.keyC);
        expect(copied, 'line 198\nline 199');
      });
    });
  });

  testWidgets('SectionHeader is a heading in sentence case', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      testComponent(const SectionHeader('Komut geçmişi')),
    );

    expect(
      tester.getSemantics(find.text('Komut geçmişi')),
      isSemantics(isHeader: true),
    );
    semantics.dispose();
  });
}
