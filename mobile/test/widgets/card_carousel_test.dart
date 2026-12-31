import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

/// Cards with these names in a row of 328 dp, like on a phone of 360 dp.
Widget _row(
  List<String> names, {
  double width = 328,
  EdgeInsets bleed = const EdgeInsets.symmetric(horizontal: 16),
  bool motion = true,
  ValueChanged<Key?>? onRest,
  double textScale = 1,
}) => testComponent(
  OverflowBox(
    maxWidth: width,
    child: CardCarousel(
      bleed: bleed,
      onRest: onRest,
      cards: [
        for (final (i, name) in names.indexed)
          SurfaceCard(
            key: ValueKey(name),
            // Not all of them are equally high by themselves.
            child: SizedBox(height: 40.0 + 20 * (i % 3), child: Text(name)),
          ),
      ],
    ),
  ),
  motion: motion,
  textScale: textScale,
);

void main() {
  Rect card(WidgetTester tester, String name) => tester.getRect(
    find.ancestor(of: find.text(name), matching: find.byType(SurfaceCard)),
  );

  /// Left edge of the row.
  double start(WidgetTester tester) =>
      tester.getRect(find.byType(CardCarousel)).left;

  /// Place of the wide dot, and the number of dots.
  (int, int) dots(WidgetTester tester) {
    final widths = [
      for (final dot
          in find
              .descendant(
                of: find.byType(Wrap),
                matching: find.byType(DecoratedBox),
              )
              .evaluate())
        dot.size!.width,
    ];
    return (widths.indexOf(AppSizes.carouselDotActive), widths.length);
  }

  Future<void> swipe(WidgetTester tester, double distance) async {
    await tester.fling(find.byType(CardCarousel), Offset(distance, 0), 800);
    await tester.pumpAndSettle();
  }

  testWidgets('rests on a card, and the next one peeks in', (tester) async {
    setScreen(tester, portrait);
    await tester.pumpWidget(_row(['A', 'B', 'C']));
    final left = start(tester);
    expect(card(tester, 'A').left, left);
    expect(card(tester, 'A').width, 308);
    expect(card(tester, 'B').left - card(tester, 'A').right, 12);
    // Up to the edge of the screen.
    expect(left + 328 + 16 - card(tester, 'B').left, 24);
    expect(dots(tester), (0, 3));

    await swipe(tester, -100);
    expect(card(tester, 'B').left, left);
    expect(dots(tester), (1, 3));

    // The last one is at the right edge of the content.
    await swipe(tester, -100);
    expect(card(tester, 'C').right, left + 328);
    expect(dots(tester), (2, 3));

    await swipe(tester, 100);
    expect(card(tester, 'B').left, left);

    // Too short and too slow to go on.
    await tester.drag(find.byType(CardCarousel), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(card(tester, 'B').left, left);
  });

  testWidgets('all cards are as high as the highest', (tester) async {
    await tester.pumpWidget(_row(['A', 'B', 'C']));
    for (final name in ['A', 'B', 'C']) {
      expect(card(tester, name).height, 80 + 32);
    }
  });

  testWidgets('one card fills the width and does not move', (tester) async {
    await tester.pumpWidget(_row(['A']));
    expect(card(tester, 'A').width, 328);
    expect(find.byType(Wrap), findsNothing);
    await tester.drag(find.byType(CardCarousel), const Offset(-100, 0));
    await tester.pump();
    expect(card(tester, 'A').left, start(tester));
    await tester.pumpAndSettle();
  });

  testWidgets('tells where it rests, not what it passes', (tester) async {
    setScreen(tester, portrait);
    final rests = <Key?>[];
    await tester.pumpWidget(_row(['A', 'B', 'C', 'D'], onRest: rests.add));
    expect(rests, isEmpty);

    // Under the finger the row is on B for a while.
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(CardCarousel)),
    );
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(-12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(card(tester, 'B').left, lessThan(start(tester) + 150));
    expect(rests, isEmpty);
    await finger.up();
    await tester.pumpAndSettle();
    expect(rests, [const ValueKey('B')]);
    rests.clear();

    // The second swipe stops the row between two cards.
    await tester.fling(find.byType(CardCarousel), const Offset(-100, 0), 800);
    while (card(tester, 'C').left > start(tester) + 100) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(card(tester, 'C').left, greaterThan(start(tester) + 2));
    expect(rests, isEmpty);
    await tester.fling(find.byType(CardCarousel), const Offset(-100, 0), 800);
    await tester.pumpAndSettle();
    expect(rests, [const ValueKey('D')]);
    rests.clear();

    // Other cards are not a movement.
    await tester.pumpWidget(_row(['A', 'B', 'C'], onRest: rests.add));
    await tester.pumpAndSettle();
    expect(rests, isEmpty);
  });

  testWidgets('many dots go on more lines', (tester) async {
    setScreen(tester, portrait);
    await tester.pumpWidget(_row([for (var i = 0; i < 40; i++) '$i']));
    expect(tester.takeException(), isNull);
    expect(dots(tester), (0, 40));
  });

  testWidgets('the shown card stays in the same frame', (tester) async {
    setScreen(tester, portrait);
    await tester.pumpWidget(_row(['A', 'B', 'C', 'D']));
    final left = start(tester);
    await swipe(tester, -100);
    expect(card(tester, 'B').left, left);

    Future<void> change(List<String> names) async {
      await tester.pumpWidget(_row(names));
      // The cards are in their place in this frame already. Only the dots move.
      List<Rect> places() => [
        for (final name in names)
          if (find.text(name).evaluate().isNotEmpty) card(tester, name),
      ];
      final first = places();
      await tester.pumpAndSettle();
      expect(places(), first);
    }

    // Another order.
    await change(['C', 'A', 'B', 'D']);
    expect(card(tester, 'B').left, left);
    expect(dots(tester), (2, 4));
    // One before it is gone.
    await change(['A', 'B', 'D']);
    expect(card(tester, 'B').left, left);
    expect(dots(tester), (1, 3));
    // A new one before it.
    await change(['N', 'A', 'B', 'D']);
    expect(card(tester, 'B').left, left);
    // It is gone itself: the next one takes its place.
    await change(['N', 'A', 'D', 'E']);
    expect(card(tester, 'D').left, left);
    // Everything behind it is gone.
    await change(['A', 'D']);
    expect(card(tester, 'D').right, left + 328);
    expect(dots(tester), (1, 2));
    // Even while a finger moves it.
    final finger = await tester.startGesture(tester.getCenter(find.text('D')));
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(30, 0));
    await tester.pump();
    final moved = card(tester, 'D').left;
    await change(['A', 'N', 'D']);
    expect(card(tester, 'D').left, moreOrLessEquals(moved));
    await finger.up();
    await tester.pumpAndSettle();
    expect(card(tester, 'D').right, left + 328);
  });

  testWidgets('jumps to its place without animations', (tester) async {
    await tester.pumpWidget(_row(['A', 'B', 'C'], motion: false));
    await tester.fling(
      find.byType(CardCarousel),
      const Offset(-100, 0),
      800,
      initialOffsetDelay: Duration.zero,
    );
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(card(tester, 'B').left, start(tester));
  });

  testWidgets('a screen reader reaches every card, but not the dots', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    setScreen(tester, portrait);
    await tester.pumpWidget(_row(['A', 'B', 'C', 'D']));
    for (final name in ['C', 'D', 'A']) {
      final node = tester.getSemantics(find.text(name));
      expect(node.label, name);
      // What TalkBack does before it reads something.
      node.owner!.performAction(node.id, SemanticsAction.showOnScreen);
      await tester.pumpAndSettle();
      final rect = card(tester, name);
      expect(rect.left, greaterThanOrEqualTo(start(tester)));
      expect(rect.right, lessThanOrEqualTo(start(tester) + 328));
    }
    semantics.dispose();
  });
}
