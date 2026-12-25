import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/screens/debug/component_gallery_screen.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/layout_checks.dart';

/// Every size and text scale a screen has to support (NFR-06).
const _variants = [
  (name: 'portrait 1.0', size: portrait, scale: 1.0),
  (name: 'portrait 1.3', size: portrait, scale: 1.3),
  (name: 'landscape 1.0', size: landscape, scale: 1.0),
  (name: 'landscape 1.3', size: landscape, scale: 1.3),
];

/// Long enough to show the whole gallery at once.
const _tall = 12000.0;

void main() {
  for (final brightness in Brightness.values) {
    for (final variant in _variants) {
      group('gallery, ${brightness.name}, ${variant.name}:', () {
        Widget gallery() => testApp(
          const ComponentGalleryScreen(),
          brightness: brightness,
          textScale: variant.scale,
        );

        testWidgets('nothing overflows', (tester) async {
          setScreen(tester, variant.size);
          await tester.pumpWidget(gallery());

          // Overflow is reported while painting, so every part has to pass
          // through the screen once.
          final position = _scrollPosition(tester);
          final step = variant.size.height / 2;
          expect(position.maxScrollExtent, greaterThan(step));
          while (true) {
            await tester.pump();
            expect(tester.takeException(), isNull);
            if (position.pixels >= position.maxScrollExtent) break;
            position.jumpTo(
              (position.pixels + step).clamp(0, position.maxScrollExtent),
            );
          }

          // The search hint is a hint, it may end with an ellipsis. So may the name
          // under a gauge: the list below has it in full.
          expectNoCutText(tester, except: [AppSearchBar, Gauge, MemberEmail]);
        });

        testWidgets('touch targets are at least 48 dp and labelled', (
          tester,
        ) async {
          // Off-screen targets are not checked, so show everything at once.
          // The width stays the same; the shell reads the orientation from the
          // screen, so landscape keeps its two columns only when wider.
          final size = variant.size.width > variant.size.height
              ? Size(variant.size.width, variant.size.width - 1)
              : Size(variant.size.width, _tall);
          setScreen(tester, size);
          await tester.pumpWidget(gallery());

          final position = _scrollPosition(tester);
          while (true) {
            await tester.pump();
            await expectAccessibleTargets(tester);
            if (position.pixels >= position.maxScrollExtent) break;
            position.jumpTo(
              (position.pixels + size.height / 2).clamp(
                0,
                position.maxScrollExtent,
              ),
            );
          }
        });

        for (final (button, layer) in [
          ('Onay diyaloğunu aç', GlassDialog),
          ('Uzun etiketli diyaloğu aç', GlassDialog),
          ('Alt sayfayı aç', GlassSheet),
          (null, GlassContextMenu<String>),
        ]) {
          testWidgets('${button ?? 'menu'} fits', (tester) async {
            setScreen(tester, variant.size);
            await tester.pumpWidget(gallery());

            // A floating button in portrait, in the header row in landscape.
            final opener = button == null
                ? find.bySemanticsLabel('Menüyü aç')
                : find.text(button);
            if (button != null) {
              // In the middle: the header row covers the edge.
              await Scrollable.ensureVisible(
                tester.element(opener),
                alignment: 0.5,
              );
              await tester.pump();
            }
            await tester.tap(opener);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 341));

            expect(tester.takeException(), isNull);
            expect(find.byType(layer), findsOneWidget);
            final screen = Offset.zero & variant.size;
            final rect = tester.getRect(find.byType(layer));
            expect(screen.contains(rect.topLeft), isTrue, reason: '$rect');
            expect(rect.bottom, lessThanOrEqualTo(screen.bottom));
            expect(rect.right, lessThanOrEqualTo(screen.right));
            expectNoCutText(tester, except: [AppSearchBar, Gauge, MemberEmail]);
            await expectAccessibleTargets(tester);
          });
        }
      });
    }
  }

  // Status bar and keyboard leave about 90 dp in landscape.
  for (final scale in [1.0, 1.3]) {
    for (final (button, action) in [
      ('Uzun etiketli diyaloğu aç', Strings.cancel),
      ('Alt sayfayı aç', 'Kaydet'),
    ]) {
      testWidgets('$button is usable above the keyboard at $scale', (
        tester,
      ) async {
        setScreen(tester, landscape);
        tester.view
          ..padding = const FakeViewPadding(top: 24)
          ..viewPadding = const FakeViewPadding(top: 24);
        await tester.pumpWidget(
          testApp(const ComponentGalleryScreen(), textScale: scale),
        );
        await Scrollable.ensureVisible(
          tester.element(find.text(button)),
          alignment: 0.5,
        );
        await tester.pump();
        await tester.tap(find.text(button));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 341));

        tester.view
          ..padding = FakeViewPadding.zero
          ..viewInsets = const FakeViewPadding(bottom: 250);
        await tester.pump();
        expect(tester.takeException(), isNull);

        await Scrollable.ensureVisible(
          tester.element(find.text(action).last),
          alignment: 0.5,
        );
        await tester.pump();
        expect(find.text(action).last.hitTestable(), findsOneWidget);
        expect(tester.getRect(find.text(action).last).bottom, lessThan(110));
      });
    }
  }

  testWidgets('a field in the sheet stays focused and visible in landscape', (
    tester,
  ) async {
    setScreen(tester, landscape);
    await tester.pumpWidget(testApp(const ComponentGalleryScreen()));
    await Scrollable.ensureVisible(
      tester.element(find.text('Alt sayfayı aç')),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(find.text('Alt sayfayı aç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 341));
    final field = find.descendant(
      of: find.byType(GlassSheet),
      matching: find.byType(TextField),
    );
    await tester.showKeyboard(field.last);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(tester.testTextInput.hasAnyClients, isTrue);
    expect(field.last.hitTestable(), findsOneWidget);
    expect(tester.getRect(field.last).bottom, lessThanOrEqualTo(160));
  });

  testWidgets('switches change theme, colour, effect and top bar', (
    tester,
  ) async {
    setScreen(tester, portrait);
    await tester.pumpWidget(testApp(const ComponentGalleryScreen()));
    expect(find.byType(BackdropFilter), findsWidgets);

    await tester.tap(find.text(Strings.glassEffect));
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(ThemeRow),
        matching: find.text(Strings.themeLight),
      ),
    );
    await tester.pump();
    ThemeData theme() => Theme.of(tester.element(find.byType(GlassTabBar)));
    expect(theme().brightness, Brightness.light);

    await tester.tap(find.bySemanticsLabel(Strings.accentTeal));
    await tester.pump();
    expect(
      theme().extension<AppColors>(),
      AppColors.of(Brightness.light, AppAccent.teal),
    );

    await tester.tap(find.text('Detay üst barı'));
    await tester.pump();
    expect(find.bySemanticsLabel(Strings.back), findsOneWidget);
  });
}

ScrollPosition _scrollPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(AppPageColumns),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;
