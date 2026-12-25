import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

/// A page with the menu. [select] changes the section like the router does.
class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  int _selected = 0;
  int builds = 0;

  void select(int index) => setState(() => _selected = index);

  @override
  Widget build(BuildContext context) => AppShell(
    selectedIndex: _selected,
    onDestinationSelected: select,
    child: Builder(
      builder: (context) {
        builds++;
        return Center(
          child: TextButton(
            onPressed: () => showGlassSheet<void>(
              context,
              title: 'Sayfa',
              content: (sheet) => TextButton(
                onPressed: () => showGlassDialog(
                  sheet,
                  title: 'Diyalog',
                  confirmLabel: 'Tamam',
                ),
                child: const Text('diyalog'),
              ),
            ),
            child: const Text('sayfa'),
          ),
        );
      },
    ),
  );
}

void main() {
  const colors = AppColors.dark;

  Rect lens(WidgetTester tester) => tester.getRect(
    find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          switch (widget.decoration) {
            BoxDecoration(:final color) =>
              color == colors.glassActive || color == colors.opaqueActive,
            _ => false,
          },
    ),
  );

  _PageState page(WidgetTester tester) =>
      tester.state<_PageState>(find.byType(_Page));

  Future<void> pumpMenu(
    WidgetTester tester, {
    Size size = portrait,
    bool glass = true,
    bool motion = true,
    bool disableAnimations = false,
    double textScale = 1,
  }) async {
    setScreen(tester, size);
    await tester.pumpWidget(
      testApp(
        const _Page(),
        glass: glass,
        motion: motion,
        disableAnimations: disableAnimations,
        textScale: textScale,
      ),
    );
  }

  Future<void> frames(WidgetTester tester, int milliseconds) async {
    for (var time = 0; time < milliseconds; time += 10) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets('only the selected tab is wide and shows its name', (
    tester,
  ) async {
    await pumpMenu(tester);
    for (final destination in AppDestination.values) {
      await tester.tap(menuTab(destination));
      await tester.pumpAndSettle();
      for (final other in AppDestination.values) {
        final isSelected = other == destination;
        expect(
          find.text(other.label),
          isSelected ? findsOneWidget : findsNothing,
        );
        expect(
          tester.getSize(menuTab(other)).width,
          isSelected ? AppSizes.tabSelected : lessThan(70),
        );
      }
      expect(lens(tester).center.dx, tester.getCenter(menuTab(destination)).dx);
    }
  });

  for (final (size, name) in [
    (portrait, 'portrait'),
    (landscape, 'landscape'),
  ]) {
    group('the lens in $name', () {
      double start(Rect rect) => size == portrait ? rect.left : rect.top;
      double end(Rect rect) => size == portrait ? rect.right : rect.bottom;

      testWidgets('stretches ahead and pulls its end after it', (tester) async {
        await pumpMenu(tester, size: size);
        final before = lens(tester);

        await tester.tap(menuTab(AppDestination.alerts));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 240));
        final stretched = lens(tester);
        await tester.pump(const Duration(milliseconds: 260));
        final after = lens(tester);

        // The leading edge has arrived, the other one has not.
        expect(end(stretched), moreOrLessEquals(end(after), epsilon: 0.5));
        expect(start(stretched), lessThan(start(after) - 1));
        expect(start(stretched), greaterThan(start(before)));
        expect(stretched.longestSide, greaterThan(after.longestSide));
        // Only the ripple of the tap is still there.
        await tester.pumpAndSettle();
        expect(lens(tester), after);

        // Backwards the other edge leads.
        await tester.tap(menuTab(AppDestination.home));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 240));
        expect(
          start(lens(tester)),
          moreOrLessEquals(start(before), epsilon: 0.5),
        );
        expect(end(lens(tester)), greaterThan(end(before) + 1));
        await tester.pumpAndSettle();
        expect(lens(tester), before);
      });

      testWidgets('turns around at any moment without a jump', (tester) async {
        await pumpMenu(tester, size: size);
        await tester.tap(menuTab(AppDestination.settings));
        await tester.pump();
        for (final (time, next) in [
          (30, AppDestination.servers),
          (90, AppDestination.settings),
          (160, AppDestination.home),
          (10, AppDestination.alerts),
        ]) {
          await frames(tester, time);
          final before = lens(tester);
          await tester.tap(menuTab(next));
          await tester.pump();
          expect(start(lens(tester)), moreOrLessEquals(start(before)));
          expect(end(lens(tester)), moreOrLessEquals(end(before)));
        }
        await tester.pumpAndSettle();
        expect(
          (lens(tester).center -
                  tester.getCenter(menuTab(AppDestination.alerts)))
              .distance,
          lessThan(0.5),
        );
      });
    });
  }

  testWidgets('moving builds nothing of the page', (tester) async {
    await pumpMenu(tester);
    await tester.tap(menuTab(AppDestination.alerts));
    await tester.pump();
    final builds = page(tester).builds;
    await frames(tester, 500);
    expect(page(tester).builds, builds);
  });

  for (final (what, motion, disabled) in [
    ('"Animasyonlar" is off', false, false),
    ('the phone removes animations', true, true),
  ]) {
    testWidgets('it moves in one frame when $what', (tester) async {
      await pumpMenu(tester, motion: motion, disableAnimations: disabled);
      await tester.tap(menuTab(AppDestination.settings));
      await tester.pump();

      expect(
        lens(tester).center.dx,
        tester.getCenter(menuTab(AppDestination.settings)).dx,
      );
      expect(find.text(Strings.navSettings), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      // The other setting is not touched.
      expect(find.byType(BackdropFilter), findsOneWidget);
    });
  }

  testWidgets('the names fit at the largest text', (tester) async {
    for (final size in [portrait, landscape]) {
      await pumpMenu(tester, size: size, textScale: 1.3);
      for (final destination in AppDestination.values) {
        await tester.tap(menuTab(destination));
        await tester.pumpAndSettle();
        final name = tester.getRect(find.text(destination.label));
        expect(lens(tester).contains(name.topLeft), isTrue);
        expect(lens(tester).contains(name.bottomRight), isTrue);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('dialogs and menus open in one frame without animations', (
    tester,
  ) async {
    for (final (type, open) in <(Type, void Function(BuildContext))>[
      (
        GlassDialog,
        (context) =>
            showGlassDialog(context, title: 'Diyalog', confirmLabel: 'Tamam'),
      ),
      (
        GlassContextMenu<int>,
        (context) => showGlassContextMenu<int>(
          context,
          items: const [
            GlassMenuItem(value: 1, icon: AppIcons.plus, label: 'Ekle'),
          ],
        ),
      ),
    ]) {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Builder(
              key: UniqueKey(),
              builder: (context) => Center(
                child: GestureDetector(
                  onTap: () => open(context),
                  child: const Text('aç'),
                ),
              ),
            ),
          ),
          motion: false,
        ),
      );
      await tester.tap(find.text('aç'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(type), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      Navigator.of(tester.element(find.byType(type))).pop();
      await tester.pump();
      await tester.pump();
      expect(find.byType(type), findsNothing);
    }
  });

  group('blur', () {
    final blur = find.byType(BackdropFilter);

    testWidgets('the menu is the only glass', (tester) async {
      await pumpMenu(tester);
      expect(blur, findsOneWidget);
    });

    testWidgets('there is none without the glass effect', (tester) async {
      await pumpMenu(tester, glass: false);
      expect(blur, findsNothing);
      expect(colors.opaqueBar.a, 1);
      // Animations stay.
      await tester.tap(menuTab(AppDestination.alerts));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('there is none from the first to the last frame of a layer', (
      tester,
    ) async {
      await pumpMenu(tester);
      await tester.tap(find.text('sayfa'));
      await tester.pump();
      expect(blur, findsNothing);
      await tester.pumpAndSettle();
      expect(blur, findsNothing);

      // A dialog on top of the sheet, and back.
      await tester.tap(find.text('diyalog'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.cancel));
      await tester.pumpAndSettle();
      expect(blur, findsNothing);

      await tester.tapAt(const Offset(180, 20));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 210));
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(blur, findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(GlassSheet), findsNothing);
      expect(blur, findsOneWidget);
    });
  });
}
