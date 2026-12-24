import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'app_shell.dart';
import 'glass/glass_top_bar.dart';

/// Frame of one screen: canvas, floating top bar, floating button and the right
/// place for snackbars.
///
/// [builder] gets the padding that keeps content clear of the floating layers.
/// Give it to the scroll view, so that content still scrolls underneath them.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    this.topBar,
    this.floatingButton,
    required this.builder,
  });

  final GlassTopBar? topBar;

  /// A `GlassFab`.
  final Widget? floatingButton;
  final Widget Function(BuildContext context, EdgeInsets padding) builder;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final navigation = AppShell.navigationOf(context);
    final system = MediaQuery.viewPaddingOf(context);
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final edge = landscape ? AppSpacing.edgeLandscape : AppSpacing.edge;

    final left =
        system.left +
        edge +
        (navigation == ShellNavigation.rail
            ? AppSizes.railMargin + AppSizes.railWidth
            : 0);
    final right = system.right + edge;

    // Space below the floating button and the snackbar taken by the tab bar.
    final tabBar = navigation == ShellNavigation.bottom
        ? AppSpacing.s16 + AppSizes.tabBar
        : 0.0;
    final fabBottom = tabBar == 0 ? AppSpacing.s16 : tabBar + AppSizes.fabGap;

    final padding = EdgeInsets.fromLTRB(
      left,
      system.top + (topBar == null ? AppSizes.identityTop : AppSizes.pageTop),
      right,
      system.bottom +
          (floatingButton != null
              ? fabBottom + AppSizes.fab + AppSpacing.s16
              : navigation == null
              ? AppSizes.identityBottom
              : navigation == ShellNavigation.rail
              ? AppSpacing.edgeLandscape
              : AppSizes.pageBottom),
    );

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final snackbarBottom = floatingButton != null
        ? AppSpacing.s12
        : tabBar == 0 || keyboardOpen
        ? AppSpacing.s16
        : tabBar + AppSizes.snackbarGap;

    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(
          insetPadding: EdgeInsets.fromLTRB(left, 0, right, snackbarBottom),
        ),
      ),
      child: Scaffold(
        backgroundColor: colors.canvas,
        body: Stack(
          children: [
            Positioned.fill(
              child: Builder(builder: (context) => builder(context, padding)),
            ),
            if (topBar case final topBar?) ...[
              // Content scrolls under the glass controls, but it must not run
              // into the clock or into a centred title, which has no background
              // of its own.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height:
                    system.top + (topBar.title == null ? 0 : AppSizes.topBar),
                child: ColoredBox(color: colors.canvas),
              ),
              Positioned(
                left: left - AppSizes.topBarOverhang,
                right: right - AppSizes.topBarOverhang,
                top: system.top,
                child: topBar,
              ),
            ],
          ],
        ),
        floatingActionButton: floatingButton == null
            ? null
            : Padding(
                padding: EdgeInsets.only(bottom: fabBottom - AppSpacing.s16),
                child: floatingButton,
              ),
      ),
    );
  }
}

/// The large title at the top of a root screen. It belongs to the content.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: AppText.largeTitle));
}

/// Content of an [AppPage]: one column in portrait, two in landscape.
class AppPageColumns extends StatelessWidget {
  const AppPageColumns({
    super.key,
    required this.padding,
    required this.leading,
    this.trailing = const [],
    this.controller,
  });

  /// The padding given by [AppPage.builder].
  final EdgeInsets padding;

  /// First column; in portrait [trailing] follows below it.
  final List<Widget> leading;
  final List<Widget> trailing;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final twoColumns =
        trailing.isNotEmpty &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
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
        spacing: AppSpacing.s16,
        children: [
          _column(leading, twoColumns),
          if (trailing.isNotEmpty) _column(trailing, twoColumns),
        ],
      ),
    );
  }

  Widget _column(List<Widget> children, bool sideBySide) => Flexible(
    flex: sideBySide ? 1 : 0,
    fit: sideBySide ? FlexFit.tight : FlexFit.loose,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s16,
      children: children,
    ),
  );
}
