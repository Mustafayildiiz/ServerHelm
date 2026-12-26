import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

ConsoleBlock _block(int id, int lines, [String text = 'line']) => (
  id: id,
  command: 'command $id',
  time: '14:32',
  lines: [for (var i = 0; i < lines; i++) ConsoleLine.log('$id $text $i')],
);

void main() {
  Future<void> show(WidgetTester tester, List<ConsoleBlock> blocks) async {
    await tester.pumpWidget(
      testComponent(
        SizedBox(
          height: 400,
          child: ConsoleOutput(blocks: blocks, onRepeat: (_) {}),
        ),
      ),
    );
    await tester.pump();
  }

  final output = find.byType(ConsoleOutput);
  Finder line(String text) => find.text(text);
  double fromTop(WidgetTester tester, String text) =>
      tester.getTopLeft(line(text)).dy - tester.getTopLeft(output).dy;
  int built(WidgetTester tester) =>
      tester.widgetList(find.byType(ConsoleRow, skipOffstage: false)).length;

  void expectAtEnd(WidgetTester tester, String last) {
    final gap =
        tester.getBottomLeft(output).dy - tester.getBottomLeft(line(last)).dy;
    expect(gap, inInclusiveRange(0, 24), reason: last);
  }

  testWidgets('few lines start at the top', (tester) async {
    await show(tester, [_block(1, 2)]);
    expect(fromTop(tester, 'command 1'), 24);
    await show(tester, [_block(1, 2), _block(2, 1)]);
    expect(fromTop(tester, 'command 1'), 24);
    expect(line('2 line 0'), findsOneWidget);
  });

  testWidgets('the end stays in view while lines come', (tester) async {
    final blocks = <ConsoleBlock>[];
    for (var id = 1; id <= 8; id++) {
      blocks.add(_block(id, 4));
      await show(tester, [...blocks]);
      if (id >= 4) expectAtEnd(tester, '$id line 3');
    }
    // A long log takes the place of one line.
    await show(tester, [...blocks, _block(9, 1)]);
    expectAtEnd(tester, '9 line 0');
    await show(tester, [...blocks, _block(9, 200)]);
    expectAtEnd(tester, '9 line 199');
    expect(built(tester), lessThan(60));
    // And less than fits.
    await show(tester, [_block(10, 2)]);
    expect(fromTop(tester, 'command 10'), 24);
  });

  testWidgets('only lines near the visible part are built', (tester) async {
    await show(tester, [_block(1, 200)]);
    expect(built(tester), lessThan(60));
    await tester.fling(output, const Offset(0, 20000), 8000);
    await tester.pumpAndSettle();
    await tester.drag(output, const Offset(0, 20000));
    await tester.pumpAndSettle();
    expect(fromTop(tester, 'command 1'), 24);
    expect(built(tester), lessThan(60));
  });

  testWidgets('what the user reads does not move', (tester) async {
    final first = [_block(1, 200), _block(2, 1)];
    await show(tester, first);
    await tester.drag(output, const Offset(0, 1500));
    await tester.pumpAndSettle();
    final visible = tester
        .widgetList<ConsoleRow>(find.byType(ConsoleRow))
        .map((row) => row.line.text)
        .firstWhere((text) => fromTop(tester, text) > 0);
    final top = fromTop(tester, visible);

    for (final blocks in [
      // A result with more lines, a new command, the oldest one removed.
      [_block(1, 200), _block(2, 120)],
      [_block(1, 200), _block(2, 120), _block(3, 5)],
      [_block(1, 200), _block(2, 120, 'other'), _block(3, 5)],
    ]) {
      await show(tester, blocks);
      expect(fromTop(tester, visible), closeTo(top, 0.01));
    }

    // Back at the end it follows again.
    await tester.fling(output, const Offset(0, -20000), 8000);
    await tester.pumpAndSettle();
    await tester.drag(output, const Offset(0, -20000));
    await tester.pumpAndSettle();
    expectAtEnd(tester, '3 line 4');
    await show(tester, [_block(3, 5), _block(4, 90)]);
    expectAtEnd(tester, '4 line 89');
  });

  testWidgets('what the user reads stays when older commands go', (
    tester,
  ) async {
    await show(tester, [_block(1, 30), _block(2, 200)]);
    await tester.drag(output, const Offset(0, 1500));
    await tester.pumpAndSettle();
    final visible = tester
        .widgetList<ConsoleRow>(find.byType(ConsoleRow))
        .map((row) => row.line.text)
        .firstWhere((text) => fromTop(tester, text) > 0);
    final top = fromTop(tester, visible);
    await show(tester, [_block(2, 200), _block(3, 40)]);
    expect(fromTop(tester, visible), closeTo(top, 0.01));
    await tester.drag(output, const Offset(0, 30));
    await tester.pumpAndSettle();
    expect(fromTop(tester, visible), greaterThan(top));
  });

  testWidgets('everything can be copied, also what was never visible', (
    tester,
  ) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    Future<void> select(Offset from, Offset to) async {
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

    const status = (
      id: 2,
      command: 'status',
      time: '14:32',
      lines: [
        ConsoleLine('CPU %34'),
        ConsoleLine('Çalışıyor', name: 'cs2', icon: Icons.check),
      ],
    );
    await show(tester, [_block(1, 200), status]);
    await select(
      tester.getTopLeft(line('status')) + const Offset(1, 4),
      tester.getBottomRight(line('Çalışıyor')) + const Offset(4, -2),
    );
    await press(LogicalKeyboardKey.keyC);
    expect(copied, 'status\nCPU %34\ncs2 Çalışıyor');

    await press(LogicalKeyboardKey.keyA);
    await press(LogicalKeyboardKey.keyC);
    expect(copied, startsWith('command 1\n1 line 0\n1 line 1\n'));
    expect(copied, endsWith('1 line 199\nstatus\nCPU %34\ncs2 Çalışıyor'));
  });
}
