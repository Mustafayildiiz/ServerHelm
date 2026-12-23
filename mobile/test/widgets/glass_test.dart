import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';

/// Long enough for every enter and exit animation.
const _settle = Duration(milliseconds: 300);

void main() {
  const colors = AppColors.dark;

  Color fillOf(WidgetTester tester, Type layer) => tester
      .widget<Material>(
        find
            .descendant(
              of: find.descendant(
                of: find.byType(layer),
                matching: find.byType(GlassSurface),
              ),
              matching: find.byType(Material),
            )
            .first,
      )
      .color!;

  group('reduced effect', () {
    const bar = GlassTabBar(selectedIndex: 0, onSelected: _ignore);

    testWidgets('is off by default: blurred and translucent', (tester) async {
      await tester.pumpWidget(testComponent(bar));

      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(fillOf(tester, GlassTabBar), colors.glassBar);
      expect(colors.glassBar.a, lessThan(1));
    });

    for (final (name, byUser) in [
      ('user setting', true),
      ('system preference', false),
    ]) {
      testWidgets('is chosen by the $name', (tester) async {
        await tester.pumpWidget(
          testComponent(
            bar,
            reduceTransparency: byUser,
            disableAnimations: !byUser,
          ),
        );

        expect(find.byType(BackdropFilter), findsNothing);
        expect(fillOf(tester, GlassTabBar), colors.opaqueBar);
        expect(colors.opaqueBar.a, 1);
      });
    }

    testWidgets('reaches dialogs, sheets and menus too', (tester) async {
      await tester.pumpWidget(
        _opener(
          (context) => showGlassDialog(
            context,
            title: 'minecraft durdurulsun mu?',
            confirmLabel: Strings.actionStop,
          ),
          reduceTransparency: true,
        ),
      );
      await _open(tester);

      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(fillOf(tester, GlassDialog).a, 1);
    });

    testWidgets('removes the animation of floating layers', (tester) async {
      await tester.pumpWidget(
        _opener(
          (context) => showGlassDialog(
            context,
            title: 'minecraft durdurulsun mu?',
            confirmLabel: Strings.actionStop,
          ),
          disableAnimations: true,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(GlassDialog), findsOneWidget);
    });
  });

  group('AppShell', () {
    Widget shell(ValueChanged<int> onSelected, {int selected = 0}) => testApp(
      AppShell(
        selectedIndex: selected,
        onDestinationSelected: onSelected,
        child: const SizedBox.expand(),
      ),
    );

    testWidgets('shows the tab bar in portrait', (tester) async {
      setScreen(tester, portrait);
      final selected = <int>[];
      await tester.pumpWidget(shell(selected.add));

      expect(find.byType(GlassNavRail), findsNothing);
      // 360×800: 16 from the edges and the bottom, 60 high.
      expect(
        tester.getRect(find.byType(GlassTabBar)),
        const Rect.fromLTWH(16, 724, 328, 60),
      );
      for (final destination in AppDestination.values) {
        await tester.tap(find.text(destination.label));
      }
      expect(selected, [0, 1, 2, 3]);
    });

    testWidgets('shows the rail in landscape', (tester) async {
      setScreen(tester, landscape);
      final selected = <int>[];
      await tester.pumpWidget(shell(selected.add));

      expect(find.byType(GlassTabBar), findsNothing);
      // 800×360: 12 from the left, 80×254 in the middle.
      expect(
        tester.getRect(find.byType(GlassNavRail)),
        const Rect.fromLTWH(12, 53, 80, 254),
      );
      for (final destination in AppDestination.values) {
        await tester.tap(find.text(destination.label));
      }
      expect(selected, [0, 1, 2, 3]);
    });

    testWidgets('follows a rotation', (tester) async {
      setScreen(tester, portrait);
      await tester.pumpWidget(shell(_ignore));
      expect(find.byType(GlassTabBar), findsOneWidget);

      setScreen(tester, landscape);
      await tester.pump();
      expect(find.byType(GlassTabBar), findsNothing);
      expect(find.byType(GlassNavRail), findsOneWidget);
    });

    testWidgets('keeps the tab bar when the keyboard opens', (tester) async {
      setScreen(tester, portrait);
      tester.view.viewInsets = const FakeViewPadding(bottom: 500);
      await tester.pumpWidget(shell(_ignore));

      expect(find.byType(GlassTabBar), findsOneWidget);
    });

    testWidgets('marks the current section with icon and semantics', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      setScreen(tester, portrait);
      await tester.pumpWidget(shell(_ignore, selected: 2));

      expect(find.byIcon(AppIcons.bellFill), findsOneWidget);
      expect(find.byIcon(AppIcons.house), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(Strings.navAlerts)),
        isSemantics(isSelected: true, isButton: true),
      );
      semantics.dispose();
    });

    testWidgets('stays clear of system bars', (tester) async {
      setScreen(tester, portrait);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      await tester.pumpWidget(shell(_ignore));

      expect(tester.getRect(find.byType(GlassTabBar)).bottom, 736);
    });
  });

  group('AppPage', () {
    Widget page({
      GlassTopBar? topBar,
      Widget? fab,
      bool inShell = true,
      ValueChanged<BuildContext>? onContext,
      ValueChanged<EdgeInsets>? onPadding,
    }) {
      final page = AppPage(
        topBar: topBar,
        floatingButton: fab,
        builder: (context, padding) {
          onContext?.call(context);
          onPadding?.call(padding);
          return AppPageColumns(
            padding: padding,
            leading: const [Text('leading')],
            trailing: const [Text('trailing')],
          );
        },
      );
      return testApp(
        inShell
            ? AppShell(
                selectedIndex: 0,
                onDestinationSelected: _ignore,
                child: page,
              )
            : page,
      );
    }

    const root = GlassTopBar.root(
      onSearch: _nothing,
      onNotifications: _nothing,
    );
    const fab = GlassFab(label: 'Sunucu ekle', onPressed: _nothingAt);

    testWidgets(
      'puts trailing content below in portrait, beside in landscape',
      (tester) async {
        setScreen(tester, portrait);
        await tester.pumpWidget(page(topBar: root));
        expect(
          tester.getTopLeft(find.text('trailing')).dy,
          greaterThan(tester.getTopLeft(find.text('leading')).dy),
        );

        setScreen(tester, landscape);
        await tester.pump();
        expect(
          tester.getTopLeft(find.text('trailing')).dy,
          tester.getTopLeft(find.text('leading')).dy,
        );
        expect(
          tester.getTopLeft(find.text('trailing')).dx,
          greaterThan(tester.getTopRight(find.text('leading')).dx),
        );
      },
    );

    testWidgets('keeps content clear of the floating layers', (tester) async {
      late EdgeInsets padding;
      setScreen(tester, portrait);
      await tester.pumpWidget(
        page(topBar: root, onPadding: (value) => padding = value),
      );
      expect(padding, const EdgeInsets.fromLTRB(16, 72, 16, 96));

      await tester.pumpWidget(
        page(inShell: false, onPadding: (value) => padding = value),
      );
      expect(padding, const EdgeInsets.fromLTRB(16, 96, 16, 32));

      setScreen(tester, landscape);
      await tester.pumpWidget(
        page(topBar: root, onPadding: (value) => padding = value),
      );
      expect(
        padding.left,
        greaterThanOrEqualTo(
          tester.getRect(find.byType(GlassNavRail)).right + 12,
        ),
      );
    });

    testWidgets('floating button is 56 dp, 16 from the edge', (tester) async {
      setScreen(tester, portrait);
      await tester.pumpWidget(page(topBar: root, fab: fab));

      final button = tester.getRect(find.byType(GlassFab));
      expect(button.size, const Size.square(56));
      expect(button.right, 344);
      expect(tester.getRect(find.byType(GlassTabBar)).top - button.bottom, 20);
      expect(find.bySemanticsLabel('Sunucu ekle'), findsOneWidget);
    });

    testWidgets('root top bar is a 98×50 capsule with two actions', (
      tester,
    ) async {
      setScreen(tester, portrait);
      final pressed = <String>[];
      await tester.pumpWidget(
        page(
          topBar: GlassTopBar.root(
            hasUnread: true,
            onSearch: () => pressed.add('search'),
            onNotifications: () => pressed.add('notifications'),
          ),
        ),
      );

      expect(
        tester.getSize(
          find.descendant(
            of: find.byType(GlassTopBar),
            matching: find.byType(GlassSurface),
          ),
        ),
        const Size(98, 50),
      );
      await tester.tap(find.bySemanticsLabel(Strings.search));
      await tester.tap(find.bySemanticsLabel(Strings.notificationsUnread));
      expect(pressed, ['search', 'notifications']);
    });

    testWidgets('detail title stays centred without a "more" button', (
      tester,
    ) async {
      setScreen(tester, portrait);
      var back = 0;
      for (final onMore in <AnchoredCallback?>[null, (_) {}]) {
        await tester.pumpWidget(
          page(
            topBar: GlassTopBar.detail(
              title: 'Ev Sunucusu',
              onBack: () => back++,
              onMore: onMore,
            ),
          ),
        );
        expect(tester.getCenter(find.text('Ev Sunucusu')).dx, 180);
      }
      await tester.tap(find.bySemanticsLabel(Strings.back));
      expect(back, 1);
    });

    group('snackbar', () {
      Future<Rect> show(WidgetTester tester, {Widget? fab}) async {
        late BuildContext context;
        await tester.pumpWidget(
          page(topBar: root, fab: fab, onContext: (value) => context = value),
        );
        showGlassSnackbar(context, 'Komut kuyruğa alındı');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        return tester.getRect(find.byType(GlassSnackbar));
      }

      testWidgets('floats 40 dp above the tab bar', (tester) async {
        setScreen(tester, portrait);
        final rect = await show(tester);

        expect((rect.left, rect.right, rect.height), (16, 344, 50));
        expect(tester.getRect(find.byType(GlassTabBar)).top - rect.bottom, 40);
      });

      testWidgets('stays clear of the floating button', (tester) async {
        setScreen(tester, portrait);
        final rect = await show(tester, fab: fab);

        expect(rect.overlaps(tester.getRect(find.byType(GlassFab))), isFalse);
        expect(tester.getRect(find.byType(GlassFab)).top - rect.bottom, 12);
      });

      testWidgets('leaves after 4 seconds and shows one at a time', (
        tester,
      ) async {
        setScreen(tester, portrait);
        late BuildContext context;
        await tester.pumpWidget(
          page(topBar: root, onContext: (value) => context = value),
        );
        showGlassSnackbar(context, 'Kaydedildi');
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        showGlassSnackbar(context, 'Hata', kind: SnackbarKind.error);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Kaydedildi'), findsNothing);
        expect(find.text('Hata'), findsOneWidget);
        expect(find.byIcon(AppIcons.xCircle), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(GlassSnackbar), findsNothing);
      });
    });
  });

  group('dialog', () {
    Future<void> open(
      WidgetTester tester,
      List<bool> results, {
      String confirmLabel = Strings.actionStop,
      ValueNotifier<bool>? confirmEnabled,
    }) async {
      setScreen(tester, portrait);
      await tester.pumpWidget(
        _opener(
          (context) async => results.add(
            await showGlassDialog(
              context,
              title: 'minecraft durdurulsun mu?',
              message: 'Bu servisi kullananların bağlantısı kesilir.',
              confirmLabel: confirmLabel,
              confirmEnabled: confirmEnabled,
            ),
          ),
        ),
      );
      await _open(tester);
      expect(find.byType(GlassDialog), findsOneWidget);
    }

    testWidgets('returns true only for the action', (tester) async {
      final results = <bool>[];
      await open(tester, results);
      expect(tester.getSize(find.byType(GlassDialog)).width, 312);

      await tester.tap(find.text(Strings.actionStop));
      await tester.pumpAndSettle();
      await _open(tester);
      await tester.tap(find.text(Strings.cancel));
      await tester.pumpAndSettle();
      await _open(tester);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      await _open(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(results, [true, false, false, false]);
      expect(find.byType(GlassDialog), findsNothing);
    });

    testWidgets('stacks the buttons when a label is too long', (tester) async {
      await open(tester, []);
      expect(
        tester.getCenter(find.text(Strings.cancel)).dy,
        tester.getCenter(find.text(Strings.actionStop)).dy,
      );
      await tester.pumpWidget(const SizedBox());

      await open(tester, [], confirmLabel: Strings.actionRestart);
      expect(
        tester.getCenter(find.text(Strings.actionRestart)).dy,
        lessThan(tester.getCenter(find.text(Strings.cancel)).dy),
      );
    });

    testWidgets('can lock the action until a condition is met', (tester) async {
      final enabled = ValueNotifier(false);
      addTearDown(enabled.dispose);
      final results = <bool>[];
      await open(tester, results, confirmEnabled: enabled);

      await tester.tap(find.text(Strings.actionStop), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(results, isEmpty);

      enabled.value = true;
      await tester.pump();
      await tester.tap(find.text(Strings.actionStop));
      await tester.pumpAndSettle();
      expect(results, [true]);
    });
  });

  group('sheet', () {
    Future<void> open(WidgetTester tester, {bool Function()? unsaved}) async {
      setScreen(tester, portrait);
      await tester.pumpWidget(
        _opener(
          (context) => showGlassSheet<void>(
            context,
            title: 'Sunucuyu düzenle',
            content: (_) => const Text('content'),
            hasUnsavedChanges: unsaved,
          ),
        ),
      );
      await _open(tester);
      expect(find.byType(GlassSheet), findsOneWidget);
    }

    /// The three ways to leave a sheet without a button.
    final ways = <String, Future<void> Function(WidgetTester)>{
      'back': (tester) => tester.binding.handlePopRoute(),
      'tap outside': (tester) => tester.tapAt(const Offset(180, 20)),
      'drag down': (tester) =>
          tester.drag(find.text('Sunucuyu düzenle'), const Offset(0, 200)),
    };

    for (final MapEntry(key: name, value: leave) in ways.entries) {
      testWidgets('closes by $name', (tester) async {
        await open(tester);
        await leave(tester);
        await tester.pumpAndSettle();

        expect(find.byType(GlassSheet), findsNothing);
      });

      testWidgets('asks before losing changes by $name', (tester) async {
        await open(tester, unsaved: () => true);
        await leave(tester);
        await tester.pumpAndSettle();
        expect(find.text(Strings.discardTitle), findsOneWidget);

        await tester.tap(find.text(Strings.cancel));
        await tester.pumpAndSettle();
        expect(find.text(Strings.discardTitle), findsNothing);
        expect(tester.getRect(find.byType(GlassSheet)).bottom, 800);

        await leave(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.text(Strings.delete));
        await tester.pumpAndSettle();
        expect(find.byType(GlassSheet), findsNothing);
      });
    }

    testWidgets('does not ask when nothing changed', (tester) async {
      await open(tester, unsaved: () => false);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();

      expect(find.byType(GlassSheet), findsNothing);
    });

    testWidgets('stays above the keyboard and below 90 % of the screen', (
      tester,
    ) async {
      setScreen(tester, portrait);
      await tester.pumpWidget(
        _opener(
          (context) => showGlassSheet<void>(
            context,
            title: 'Filtrele',
            content: (_) => const SizedBox(height: 2000),
          ),
        ),
      );
      await _open(tester);
      expect(
        tester.getSize(find.byType(GlassSheet)).height,
        lessThanOrEqualTo(720),
      );

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      final rect = tester.getRect(find.byType(GlassSheet));
      expect(rect.bottom, 500);
      expect(rect.top, greaterThanOrEqualTo(0));
    });
  });

  testWidgets('context menu returns the chosen item', (tester) async {
    setScreen(tester, portrait);
    final results = <String?>[];
    await tester.pumpWidget(
      _opener(
        (context) async => results.add(
          await showGlassContextMenu<String>(
            context,
            items: const [
              GlassMenuItem(
                value: 'edit',
                icon: AppIcons.pencil,
                label: 'Sunucuyu düzenle',
              ),
              GlassMenuItem(
                value: 'revoke',
                icon: AppIcons.key,
                label: 'Ajan anahtarını iptal et',
              ),
            ],
          ),
        ),
      ),
    );

    await _open(tester);
    // Wide enough for its longest label, on one line.
    final width = tester.getSize(find.byType(GlassContextMenu<String>)).width;
    expect(width, greaterThanOrEqualTo(240));
    expect(tester.getSize(find.text('Ajan anahtarını iptal et')).height, 24);
    await tester.tap(find.text('Sunucuyu düzenle'));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(results, ['edit', null]);
  });

  testWidgets('system bars match the theme', (tester) async {
    await tester.pumpWidget(testComponent(const SizedBox()));

    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.light);
  });
}

void _ignore(int _) {}
void _nothing() {}
void _nothingAt(BuildContext _) {}

/// A screen with an "open" button that calls [onPressed] with its context.
Widget _opener(
  void Function(BuildContext context) onPressed, {
  bool reduceTransparency = false,
  bool disableAnimations = false,
}) => testComponent(
  Builder(
    builder: (context) => TextButton(
      onPressed: () => onPressed(context),
      child: const Text('open'),
    ),
  ),
  reduceTransparency: reduceTransparency,
  disableAnimations: disableAnimations,
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(_settle);
}
