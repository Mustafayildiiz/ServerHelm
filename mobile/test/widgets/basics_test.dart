import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

void main() {
  const colors = AppColors.dark;

  group('AppButton', () {
    testWidgets('is a 48 dp pill that reports taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        testComponent(AppButton(label: 'Kaydet', onPressed: () => taps++)),
      );

      await tester.tap(find.byType(AppButton));

      expect(taps, 1);
      expect(tester.getSize(find.byType(FilledButton)).height, 48);
    });

    testWidgets('ignores taps and keeps its size while busy', (tester) async {
      var taps = 0;
      Widget button({required bool busy}) => testComponent(
        AppButton(
          label: 'Giriş yap',
          busy: busy,
          expand: false,
          onPressed: () => taps++,
        ),
      );
      await tester.pumpWidget(button(busy: false));
      final size = tester.getSize(find.byType(FilledButton));

      await tester.pumpWidget(button(busy: true));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byType(AppButton), warnIfMissed: false);

      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.getSize(find.byType(FilledButton)), size);
      expect(find.bySemanticsLabel('Giriş yap'), findsOneWidget);
    });

    testWidgets('looks disabled without a callback', (tester) async {
      await tester.pumpWidget(
        testComponent(const AppButton(label: 'Kaydet', onPressed: null)),
      );

      final material = tester.widget<Material>(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.byType(Material),
        ),
      );
      expect(material.color, colors.raised);
      expect(material.textStyle!.color, colors.textTertiary);
    });
  });

  testWidgets('AppIconButton has a label, a dot and a disabled state', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      testComponent(
        Row(
          children: [
            AppIconButton(
              icon: AppIcons.funnel,
              label: Strings.filterActive,
              showDot: true,
              onPressed: () {},
            ),
            const AppIconButton(
              icon: AppIcons.stop,
              label: Strings.actionStop,
              danger: true,
              onPressed: null,
            ),
          ],
        ),
      ),
    );

    expect(
      tester.getSemantics(find.bySemanticsLabel(Strings.filterActive)),
      isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(Strings.actionStop)),
      isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
    );
    expect(
      tester.getSize(find.byType(AppIconButton).first),
      const Size.square(48),
    );
    semantics.dispose();
  });

  testWidgets('StatusBadge shows icon and text, 28 dp high', (tester) async {
    await tester.pumpWidget(
      testComponent(
        const StatusBadge(kind: StatusKind.success, label: 'Çevrimiçi'),
      ),
    );

    expect(find.byIcon(AppIcons.checkCircle), findsOneWidget);
    expect(find.text('Çevrimiçi'), findsOneWidget);
    expect(tester.getSize(find.byType(StatusBadge)).height, 28);
  });

  testWidgets('AppFilterChip marks the selection with more than colour', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var tapped = '';
    await tester.pumpWidget(
      testComponent(
        FilterChipWrap(
          children: [
            for (final label in ['Tümü', 'Uyarı'])
              AppFilterChip(
                label: label,
                selected: label == 'Tümü',
                onTap: () => tapped = label,
              ),
          ],
        ),
      ),
    );

    expect(find.byIcon(AppIcons.check), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Tümü')),
      isSemantics(isSelected: true, isButton: true),
    );
    await tester.tap(find.text('Uyarı'));
    expect(tapped, 'Uyarı');
    semantics.dispose();
  });

  testWidgets('Segment selects one option', (tester) async {
    var selected = 30;
    await tester.pumpWidget(
      testComponent(
        StatefulBuilder(
          builder: (context, setState) => Segment<int>(
            options: const {7: '7 gün', 30: '30 gün', 90: '90 gün'},
            selected: selected,
            onChanged: (value) => setState(() => selected = value),
          ),
        ),
      ),
    );

    await tester.tap(find.text('90 gün'));
    await tester.pump();

    expect(selected, 90);
    expect(tester.getSize(find.byType(Segment<int>)).height, 48);
  });

  group('PermissionRow', () {
    testWidgets('toggles from anywhere and is read as one switch', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      bool? changed;
      await tester.pumpWidget(
        testComponent(
          ListGroup(
            children: [
              PermissionRow(
                label: 'Log okuma',
                stateText: 'İzin yok',
                value: false,
                onChanged: (value) => changed = value,
              ),
            ],
          ),
        ),
      );

      expect(
        tester.getSemantics(find.byType(PermissionRow)),
        isSemantics(
          label: 'Log okuma\nİzin yok',
          hasToggledState: true,
          isToggled: false,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text('Log okuma'));
      expect(changed, isTrue);
      semantics.dispose();
    });

    testWidgets('opens its details, only the switch toggles', (tester) async {
      var opened = 0;
      final changes = <bool>[];
      await tester.pumpWidget(
        testComponent(
          ListGroup(
            children: [
              PermissionRow(
                label: 'CPU > %90 · 5 dk',
                stateText: 'Açık',
                value: true,
                onChanged: changes.add,
                onTap: () => opened++,
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.text('CPU > %90 · 5 dk'));
      expect(opened, 1);
      expect(changes, isEmpty);
      await tester.tap(find.byType(AppSwitch));
      expect(opened, 1);
      expect(changes, [false]);
    });
  });

  testWidgets('ToggleRow toggles from anywhere and is read as one switch', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final changes = <bool>[];
    await tester.pumpWidget(
      testComponent(
        ListGroup(
          children: [
            ToggleRow(
              label: 'Cam efekti',
              description: 'Kapatınca menü düz renk olur.',
              value: true,
              onChanged: changes.add,
            ),
          ],
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(ToggleRow)),
      isSemantics(
        label: 'Cam efekti\nKapatınca menü düz renk olur.',
        isToggled: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.text('Kapatınca menü düz renk olur.'));
    await tester.tap(find.byType(AppSwitch));
    expect(changes, [false, false]);
    semantics.dispose();
  });

  test('MeterLevel follows the limits of docs/17', () {
    expect(MeterLevel.fromPercent(null), MeterLevel.normal);
    expect(MeterLevel.fromPercent(79.9), MeterLevel.normal);
    expect(MeterLevel.fromPercent(80), MeterLevel.warning);
    expect(MeterLevel.fromPercent(90), MeterLevel.warning);
    expect(MeterLevel.fromPercent(90.1), MeterLevel.error);
  });

  group('AppTextField', () {
    testWidgets('links label and error to the input', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        testComponent(
          const AppTextField(label: 'E-posta', error: 'Bu alan zorunlu.'),
        ),
      );

      expect(
        tester.getSemantics(find.byType(TextField)),
        isSemantics(label: 'E-posta', isTextField: true),
      );
      expect(find.text('Bu alan zorunlu.'), findsOneWidget);
      final decoration = tester
          .widget<TextField>(find.byType(TextField))
          .decoration!;
      expect(decoration.enabledBorder!.borderSide.color, colors.error);
      expect(tester.getSize(find.byType(TextField)).height, 48);
      semantics.dispose();
    });

    testWidgets('shows and hides a password', (tester) async {
      await tester.pumpWidget(
        testComponent(const AppTextField(label: 'Parola', obscure: true)),
      );
      bool obscured() =>
          tester.widget<TextField>(find.byType(TextField)).obscureText;

      expect(obscured(), isTrue);
      await tester.tap(find.bySemanticsLabel(Strings.showPassword));
      await tester.pump();
      expect(obscured(), isFalse);
      await tester.tap(find.bySemanticsLabel(Strings.hidePassword));
      await tester.pump();
      expect(obscured(), isTrue);
    });

    testWidgets('icons inside inputs are 24 dp', (tester) async {
      await tester.pumpWidget(
        testComponent(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppTextField(label: 'Parola', obscure: true),
              AppSearchBar(hint: 'Sunucu ara'),
            ],
          ),
        ),
      );

      for (final icon in [AppIcons.eye, AppIcons.search]) {
        // The box also covers the 48 dp slot, the glyph is what counts.
        final glyph = tester.widget<RichText>(
          find.descendant(
            of: find.byIcon(icon),
            matching: find.byType(RichText),
          ),
        );
        expect(glyph.text.style!.fontSize, 24);
      }
    });
  });

  group('CodeField', () {
    testWidgets('accepts a pasted code with a space', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final completed = <String>[];
      await tester.pumpWidget(
        testComponent(
          CodeField(controller: controller, onCompleted: completed.add),
        ),
      );

      await tester.enterText(find.byType(TextField), '482 915');
      await tester.pump();

      expect(controller.text, '482915');
      expect(completed, ['482915']);
      for (final digit in '482915'.split('')) {
        expect(find.text(digit), findsOneWidget);
      }
    });

    testWidgets('keeps the cells inside a narrow screen', (tester) async {
      setScreen(tester, portrait);
      await tester.pumpWidget(testComponent(const CodeField()));

      expect(tester.getSize(find.byType(CodeField)), const Size(328, 56));
      expect(tester.takeException(), isNull);
    });
  });

  group('AppSearchBar', () {
    testWidgets('filter button tells whether a filter is active', (
      tester,
    ) async {
      var opened = 0;
      Widget bar({required bool active}) => testComponent(
        AppSearchBar(
          hint: 'Ara',
          filterActive: active,
          onFilter: () => opened++,
        ),
      );
      await tester.pumpWidget(bar(active: false));
      expect(find.bySemanticsLabel(Strings.filter), findsOneWidget);

      await tester.pumpWidget(bar(active: true));
      await tester.tap(find.bySemanticsLabel(Strings.filterActive));
      expect(opened, 1);
    });
  });

  testWidgets('controls react to the keyboard', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      testComponent(
        AppFilterChip(label: 'Uyarı', selected: false, onTap: () => taps++),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(taps, 1);
  });
}
