import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/sliding_mark.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/marks.dart';

/// Three options, and how often the page around them is built.
class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  int selected = 0;
  int builds = 0;

  void select(int value) => setState(() => selected = value);

  @override
  Widget build(BuildContext context) {
    builds++;
    return Segment(
      options: const {0: 'Bir', 1: 'İki', 2: 'Üç'},
      selected: selected,
      onChanged: select,
    );
  }
}

void main() {
  MarkEdges mark(WidgetTester tester) =>
      markIn(tester, find.byType(Segment<int>));

  _PageState page(WidgetTester tester) =>
      tester.state<_PageState>(find.byType(_Page));

  Future<void> frames(WidgetTester tester, int milliseconds) async {
    for (var time = 0; time < milliseconds; time += 10) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  const first = (start: 0.0, end: 0.0);
  const last = (start: 2.0, end: 2.0);

  testWidgets('the pill stretches on its way and rests on the new option', (
    tester,
  ) async {
    await tester.pumpWidget(testComponent(const _Page()));
    expect(mark(tester), first);

    await tester.tap(find.text('Üç'));
    await tester.pump();
    await frames(tester, 60);
    final moving = mark(tester);
    expect(moving.start, inExclusiveRange(0, 2));
    expect(moving.end, inExclusiveRange(moving.start, 2));

    await tester.pumpAndSettle();
    expect(mark(tester), last);

    await tester.tap(find.text('Bir'));
    await tester.pump();
    await frames(tester, 60);
    final back = mark(tester);
    // Now the other edge goes ahead.
    expect(2 - back.start, greaterThan(2 - back.end));
    await tester.pumpAndSettle();
    expect(mark(tester), first);
  });

  testWidgets('a slow first frame does not shorten the slide', (tester) async {
    await tester.pumpWidget(testComponent(const _Page()));
    await tester.tap(find.text('Üç'));
    await tester.pump(const Duration(seconds: 1));
    expect(mark(tester), first);
    // The ticker starts to count here, however late this frame is.
    await tester.pump(const Duration(seconds: 1));
    expect(mark(tester), first);
    await frames(tester, 40);
    expect(mark(tester).end, inExclusiveRange(0, 2));
  });

  testWidgets('another choice in the middle continues from there', (
    tester,
  ) async {
    await tester.pumpWidget(testComponent(const _Page()));
    await tester.tap(find.text('Üç'));
    await tester.pump();
    await frames(tester, 80);
    final before = mark(tester);

    await tester.tap(find.text('Bir'));
    await tester.pump();
    final after = mark(tester);
    expect(after.start, moreOrLessEquals(before.start, epsilon: 0.001));
    expect(after.end, moreOrLessEquals(before.end, epsilon: 0.001));
    await tester.pumpAndSettle();
    expect(mark(tester), first);
  });

  testWidgets('a finger pulls the pill', (tester) async {
    await tester.pumpWidget(testComponent(const _Page()));
    final width = tester.getSize(find.byType(Segment<int>)).width;

    // A little way is not a choice.
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Bir')),
    );
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveBy(Offset(width / 12, 0));
    await tester.pump();
    expect(mark(tester).start, inExclusiveRange(0, 1));
    expect(page(tester).selected, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(page(tester).selected, 0);
    expect(mark(tester), first);

    // Further than the last option is impossible.
    final far = await tester.startGesture(tester.getCenter(find.text('Bir')));
    await far.moveBy(const Offset(20, 0));
    await far.moveBy(Offset(width * 2, 0));
    await tester.pump();
    expect(mark(tester), last);
    await far.up();
    await tester.pumpAndSettle();
    expect(page(tester).selected, 2);
    expect(mark(tester), last);
  });

  for (final (name, motion, system) in [
    ('the setting', false, false),
    ('the phone', true, true),
  ]) {
    testWidgets('it jumps when $name switches animations off', (tester) async {
      await tester.pumpWidget(
        testApp(
          const Scaffold(body: _Page()),
          motion: motion,
          disableAnimations: system,
        ),
      );
      await tester.tap(find.text('Üç'));
      await tester.pump();
      expect(mark(tester), last);
    });
  }

  testWidgets('a slide does not build the page', (tester) async {
    await tester.pumpWidget(testComponent(const _Page()));
    await tester.tap(find.text('Üç'));
    await tester.pump();
    final builds = page(tester).builds;
    await tester.pumpAndSettle();
    expect(page(tester).builds, builds);
  });

  testWidgets('a meter moves to a new value but not to its first one', (
    tester,
  ) async {
    double share() => tester
        .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .widthFactor!;
    await tester.pumpWidget(testComponent(const Meter(percent: 20)));
    expect(share(), 0.2);
    await tester.pumpWidget(testComponent(const Meter(percent: 60)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(share(), inExclusiveRange(0.2, 0.6));
    await tester.pumpAndSettle();
    expect(share(), 0.6);
  });

  testWidgets('a button is smaller while it is pressed', (tester) async {
    var busy = false;
    await tester.pumpWidget(
      testComponent(
        StatefulBuilder(
          builder: (_, setState) => AppButton(
            label: 'Kaydet',
            busy: busy,
            onPressed: () => setState(() => busy = true),
          ),
        ),
      ),
    );
    double scale() =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(AppButton)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(scale(), AppMotion.pressedButtonScale);
    await gesture.up();
    await tester.pump();
    await tester.pump();
    expect(busy, isTrue);
    expect(scale(), 1);
  });
}
