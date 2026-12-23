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
    const badge = StatusBadge(kind: StatusKind.success, label: 'Çevrimiçi');

    testWidgets('shows a missing value as "-"', (tester) async {
      await tester.pumpWidget(
        testComponent(
          const ServerCard(
            name: 'Ev Sunucusu',
            subtitle: '12 gün çalışıyor',
            badge: badge,
            cpuPercent: 34,
          ),
        ),
      );

      expect(find.text('%34'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
      expect(find.byType(Meter), findsNWidgets(2));
    });

    testWidgets('a note replaces the meters', (tester) async {
      var opened = 0;
      await tester.pumpWidget(
        testComponent(
          ServerCard(
            name: 'Atölye NAS',
            subtitle: '12 dk önce görüldü',
            badge: const StatusBadge(
              kind: StatusKind.neutral,
              label: 'Çevrimdışı',
            ),
            note: 'Ajan çevrimdışı.',
            onTap: () => opened++,
          ),
        ),
      );

      expect(find.byType(Meter), findsNothing);
      await tester.tap(find.text('Ajan çevrimdışı.'));
      expect(opened, 1);
    });

    testWidgets('a long badge moves below the title', (tester) async {
      setScreen(tester, portrait);
      Future<void> pump(String label, double textScale) => tester.pumpWidget(
        testComponent(
          ServerCard(
            name: 'Salondaki yeni sunucu',
            subtitle: 'Henüz görülmedi',
            badge: StatusBadge(kind: StatusKind.neutral, label: label),
          ),
          textScale: textScale,
        ),
      );
      bool isBelow() =>
          tester.getTopLeft(find.byType(StatusBadge)).dy >
          tester.getBottomLeft(find.text('Henüz görülmedi')).dy;

      await pump('Uyarı', 1);
      expect(isBelow(), isFalse);
      await pump('Eşleşme bekliyor', 1.3);
      expect(isBelow(), isTrue);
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

  testWidgets('AlertRow icon follows the severity', (tester) async {
    for (final (kind, icon, color) in [
      (StatusKind.warning, AppIcons.warning, colors.warning),
      (StatusKind.error, AppIcons.xCircle, colors.error),
      (StatusKind.success, AppIcons.checkCircle, colors.success),
    ]) {
      await tester.pumpWidget(
        testComponent(
          AlertRow(kind: kind, title: 'CPU %92', subtitle: 'Ev Sunucusu'),
        ),
      );
      final element = tester.element(find.byIcon(icon));
      final widget = element.widget as Icon;
      expect(widget.color ?? IconTheme.of(element).color, color);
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
              email: 'ipek@example.com',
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
      expect(box.overlaps(tester.getRect(find.text('line 0'))), isFalse);
    });

    testWidgets('copies selected lines with line breaks', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(testComponent(const LogBox(lines: lines)));

      final drag = await tester.startGesture(
        tester.getTopLeft(find.text(lines.first)) + const Offset(1, 4),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await drag.moveTo(
        tester.getBottomRight(find.text(lines.last)) + const Offset(4, -2),
      );
      await tester.pump();
      await drag.up();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(copied, lines.join('\n'));
    });
  });

  testWidgets('SectionHeader uses Turkish upper case', (tester) async {
    await tester.pumpWidget(testComponent(const SectionHeader('Bildirimler')));

    expect(find.text('BİLDİRİMLER'), findsOneWidget);
  });
}
