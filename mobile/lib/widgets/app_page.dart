import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'app_filter_chip.dart';
import 'app_icon_button.dart';
import 'app_link.dart';
import 'app_shell.dart';
import 'glass/glass_fab.dart';
import 'glass/glass_top_bar.dart';
import 'keyboard_space.dart';
import 'save_bar.dart';
import 'slide_away.dart';
import 'submit_button.dart';

/// The main button of a page: floating in portrait, in the header row in landscape.
typedef PageAction = ({String label, AnchoredCallback onPressed});

/// Frame of one screen: canvas, top bar, main button and the right place for snackbars.
///
/// In portrait the controls of the top bar float above the content. In landscape they
/// are in a fixed header row together with the title, the [tool] and the [action].
///
/// [builder] gets the padding that keeps content clear of the floating layers. Give it
/// to the scroll view, so that content still scrolls underneath them. The keyboard makes
/// the area of the content smaller without building anything again.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    this.topBar,
    this.tool,
    this.action,
    this.saveBar,
    this.showsSaveBar = false,
    this.startsWithFilters = false,
    this.showsTabBar = true,
    required this.builder,
  });

  final GlassTopBar? topBar;

  /// Search field, segment or [HeaderButton] for the header row. Shown only in
  /// landscape: in portrait it belongs to the content or to the [saveBar].
  final Widget? tool;
  final PageAction? action;

  /// Slides in at the lower edge while [showsSaveBar] is true, only in portrait. For a
  /// page without the menu and without an [action].
  final SaveBar? saveBar;
  final bool showsSaveBar;

  /// The content starts with a row of chips. In landscape it moves up a little.
  final bool startsWithFilters;

  /// Whether the menu stays below the page in portrait.
  final bool showsTabBar;
  final Widget Function(BuildContext context, EdgeInsets padding) builder;

  /// Height at the top of the page that [context] is on where controls or a title cover
  /// the content.
  static double coveredTopOf(BuildContext context) =>
      _PageScope.of(context)?.coveredTop ?? 0;

  /// Space at the bottom that a snackbar keeps free on this page.
  static double snackbarBottomOf(BuildContext context) =>
      _PageScope.of(context)?.snackbarBottom ?? 0;

  /// Whether [context] is on a page with a [GlassHeaderRow].
  static bool hasHeaderRow(BuildContext context) =>
      _PageScope.of(context)?.headerRow ?? false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final navigation = switch (AppShell.navigationOf(context)) {
      ShellNavigation.bottom when !showsTabBar => null,
      final navigation => navigation,
    };
    final system = MediaQuery.viewPaddingOf(context);
    final title = topBar?.title;
    final headerRow =
        title != null &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final isRoot = topBar?.isRoot ?? false;
    final floating = action != null && !headerRow;
    final saving = showsSaveBar && !headerRow;
    final saveBarHeight = saving ? SaveBar.heightOf(context) : 0.0;

    final left =
        system.left +
        (navigation == ShellNavigation.rail
            ? AppSizes.pageStart
            : AppSpacing.edge);
    final right = system.right + AppSpacing.edge;

    // Space below the floating button and the snackbar taken by the tab bar.
    final tabBar = navigation == ShellNavigation.bottom
        ? AppSpacing.s16 + AppSizes.tabBar
        : 0.0;
    final fabBottom = tabBar == 0 ? AppSpacing.s16 : tabBar + AppSizes.fabGap;

    final padding = EdgeInsets.fromLTRB(
      left,
      system.top +
          switch (topBar) {
            null => AppSizes.identityTop,
            _ when headerRow =>
              startsWithFilters
                  ? AppSizes.pageTopFilters
                  : AppSizes.pageTopLandscape,
            _ when title == null => AppSizes.identityTop,
            _ when isRoot => AppSpacing.s8,
            _ => AppSizes.pageTop,
          },
      right,
      system.bottom +
          (saving
              ? saveBarHeight - system.bottom + AppSpacing.s16
              : floating
              ? fabBottom + AppSizes.fab + AppSpacing.s16
              : headerRow
              ? AppSpacing.s16
              : navigation == null
              ? AppSizes.identityBottom
              : AppSizes.pageBottom),
    );

    // The scaffold puts a snackbar above the floating button by itself.
    final snackbarGap = saving
        ? saveBarHeight - system.bottom + AppSpacing.s12
        : floating
        ? AppSpacing.s12
        : tabBar == 0
        ? AppSpacing.s16
        : tabBar + AppSizes.snackbarGap;

    final theme = Theme.of(context);
    final page = _PageScope(
      title: isRoot && !headerRow ? title : null,
      headerRow: headerRow,
      coveredTop: title == null || (isRoot && !headerRow) ? 0 : padding.top,
      snackbarBottom: snackbarGap + (floating ? fabBottom + AppSizes.fab : 0),
      child: Theme(
        data: theme.copyWith(
          snackBarTheme: theme.snackBarTheme.copyWith(
            insetPadding: EdgeInsets.fromLTRB(left, 0, right, snackbarGap),
          ),
        ),
        child: Scaffold(
          backgroundColor: colors.canvas,
          // The keyboard is handled below, see [PageAboveKeyboard].
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              Positioned.fill(
                child: PageAboveKeyboard(
                  child: Builder(
                    builder: (context) => builder(context, padding),
                  ),
                ),
              ),
              if (saveBar case final saveBar? when !headerRow)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SlideAway(isOpen: saving, child: saveBar),
                ),
              if (topBar case final topBar?) ...[
                // Content scrolls under the floating controls, but it must not run into
                // the clock or into a title, which has no background of its own.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height:
                      system.top +
                      (headerRow || (title != null && !isRoot)
                          ? AppSizes.topBar
                          : 0),
                  child: ColoredBox(color: colors.canvas),
                ),
                if (headerRow)
                  Positioned(
                    left: left - (topBar.isRoot ? 0 : AppSizes.topBarOverhang),
                    right:
                        right -
                        (topBar.hasEndButton ? AppSizes.topBarOverhang : 0),
                    top: system.top,
                    child: GlassHeaderRow(
                      bar: topBar,
                      tool: tool,
                      action: switch (action) {
                        final action? => Builder(
                          builder: (context) => AppIconButton(
                            icon: AppIcons.plus,
                            label: action.label,
                            onPressed: () => action.onPressed(context),
                          ),
                        ),
                        null => null,
                      },
                    ),
                  )
                else
                  Positioned(
                    left: left - AppSizes.topBarOverhang,
                    right: right - AppSizes.topBarOverhang,
                    top: system.top,
                    child: topBar,
                  ),
              ],
            ],
          ),
          floatingActionButton: switch (action) {
            _ when !floating => null,
            final action? => Padding(
              padding: EdgeInsets.only(bottom: fabBottom - AppSpacing.s16),
              child: GlassFab(label: action.label, onPressed: action.onPressed),
            ),
            null => null,
          },
        ),
      ),
    );
    return showsTabBar ? page : WithoutTabBar(child: page);
  }
}

/// What the content has to know about its page.
class _PageScope extends InheritedWidget {
  const _PageScope({
    required this.title,
    required this.headerRow,
    required this.coveredTop,
    required this.snackbarBottom,
    required super.child,
  });

  /// The large title that the content has to start with.
  final String? title;
  final bool headerRow;
  final double coveredTop;
  final double snackbarBottom;

  static _PageScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PageScope>();

  @override
  bool updateShouldNotify(_PageScope oldWidget) =>
      title != oldWidget.title ||
      headerRow != oldWidget.headerRow ||
      coveredTop != oldWidget.coveredTop ||
      snackbarBottom != oldWidget.snackbarBottom;
}

/// The large title of a root screen in portrait, on the same line as the top bar.
class _PageTitle extends StatelessWidget {
  const _PageTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    // Two buttons, the edge around them and a gap.
    padding: const EdgeInsets.only(
      right: 2 * AppSizes.touch + 2 * AppSizes.border + AppSpacing.s8,
    ),
    child: Semantics(
      header: true,
      child: Text(text, style: AppText.largeTitle),
    ),
  );
}

/// Content of an [AppPage]: one column in portrait, two in landscape.
///
/// Builds all its children at once. For a list that can become long use [AppPageList].
class AppPageColumns extends StatelessWidget {
  const AppPageColumns({
    super.key,
    required this.padding,
    required this.leading,
    this.trailing = const [],
    this.minColumn = 0,
    this.controller,
  });

  /// The padding given by [AppPage.builder].
  final EdgeInsets padding;

  /// The width that a column needs with the usual text size. With less, [trailing]
  /// follows below [leading] in landscape too.
  final double minColumn;

  /// Whether there is room for two columns.
  static bool areSideBySide(
    BuildContext context,
    EdgeInsets padding, {
    double minColumn = 0,
  }) {
    // Only what is needed: the keyboard must not build the page again.
    final width = MediaQuery.sizeOf(context).width;
    final column = (width - padding.horizontal - AppSpacing.s16) / 2;
    return MediaQuery.orientationOf(context) == Orientation.landscape &&
        column >= MediaQuery.textScalerOf(context).scale(minColumn);
  }

  /// First column; in portrait [trailing] follows below it.
  final List<Widget> leading;
  final List<Widget> trailing;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final twoColumns =
        trailing.isNotEmpty &&
        areSideBySide(context, padding, minColumn: minColumn);
    final gap = landscape ? AppSpacing.s12 : AppSpacing.s16;
    final title = _PageScope.of(context)?.title;
    return SingleChildScrollView(
      controller: controller,
      padding: padding,
      // Lets a surrounding RefreshIndicator work with short content too.
      physics: const AlwaysScrollableScrollPhysics(),
      // The same widgets in both directions: rotating the phone or a new result must
      // not replace a field that has the focus.
      child: Flex(
        direction: twoColumns ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: twoColumns
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.stretch,
        spacing:
            AppSpacing.s16 -
            (twoColumns ? 0 : _headingEdge(trailing.firstOrNull)),
        children: [
          _column(
            [if (title != null) _PageTitle(title), ...leading],
            twoColumns,
            gap,
          ),
          if (trailing.isNotEmpty) _column(trailing, twoColumns, gap),
        ],
      ),
    );
  }

  Widget _column(List<Widget> children, bool sideBySide, double gap) =>
      Flexible(
        flex: sideBySide ? 1 : 0,
        fit: sideBySide ? FlexFit.tight : FlexFit.loose,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: _withGaps(children, gap),
        ),
      );
}

/// Content of an [AppPage] that is mainly a list of cards: one column in portrait, two
/// in landscape unless they are [fullWidth]. Cards are built when they come near the
/// screen.
class AppPageList extends StatelessWidget {
  const AppPageList({
    super.key,
    required this.padding,
    this.header = const [],
    required this.itemCount,
    required this.itemBuilder,
    this.fullWidth = false,
    this.isJoined,
    this.controller,
  }) : assert(isJoined == null || fullWidth);

  /// The padding given by [AppPage.builder].
  final EdgeInsets padding;

  /// Above the list and always built, for example search and filters.
  final List<Widget> header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Keeps one column in landscape, for wide rows that are close to each other.
  final bool fullWidth;

  /// Whether the item at an index and the next one are parts of the same card, see
  /// `ListGroupRow`. There is no gap between them.
  final bool Function(int index)? isJoined;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final gap = landscape ? AppSpacing.s12 : AppSpacing.s16;
    final itemGap = landscape && fullWidth && isJoined == null
        ? AppSpacing.s8
        : gap;
    final columns = landscape && !fullWidth ? 2 : 1;
    final title = _PageScope.of(context)?.title;
    final top = [if (title != null) _PageTitle(title), ...header];
    return CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (top.isNotEmpty)
          SliverPadding(
            padding: padding.copyWith(
              top: padding.top - _touchEdge(top.first),
              bottom: itemCount == 0 ? null : gap - _touchEdge(top.last),
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _withGaps(top, gap),
              ),
            ),
          ),
        if (itemCount > 0)
          SliverPadding(
            padding: top.isEmpty ? padding : padding.copyWith(top: 0),
            sliver: SliverList.separated(
              itemCount: (itemCount / columns).ceil(),
              separatorBuilder: (_, index) => SizedBox(
                height: isJoined?.call(index) ?? false ? 0 : itemGap,
              ),
              itemBuilder: (context, row) => columns == 1
                  ? itemBuilder(context, row)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.s16,
                      children: [
                        for (
                          var i = row * columns;
                          i < (row + 1) * columns;
                          i++
                        )
                          Expanded(
                            child: i < itemCount
                                ? itemBuilder(context, i)
                                : const SizedBox.shrink(),
                          ),
                      ],
                    ),
            ),
          ),
      ],
    );
  }
}

/// A widget whose first line is a heading as high as a touch target. What is empty above
/// the text is a part of the gap.
abstract interface class StartsWithHeading implements Widget {}

/// Touch area above and below what is visible of [widget]. Gaps are measured from what
/// is visible.
double _touchEdge(Widget widget) => switch (widget) {
  FilterChipWrap() || FilterRow() => (AppSizes.touch - AppSizes.chip) / 2,
  // Its touch area has to stay clear of the header row.
  HeaderLink() => AppSpacing.s8,
  _ => 0,
};

double _headingEdge(Widget? widget) =>
    widget is StartsWithHeading ? AppSpacing.s8 : 0;

List<Widget> _withGaps(List<Widget> children, double gap) => [
  for (final (i, child) in children.indexed) ...[
    if (i > 0)
      SizedBox(
        height: math.max(
          0,
          gap -
              _touchEdge(children[i - 1]) -
              _touchEdge(child) -
              _headingEdge(child),
        ),
      ),
    child,
  ],
];
