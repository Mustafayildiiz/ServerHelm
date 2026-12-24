import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import 'glass_dialog.dart';
import 'glass_route.dart';
import 'glass_surface.dart';

/// Opens a [GlassSheet]. Close it with `Navigator.of(context).pop(result)`.
///
/// While [hasUnsavedChanges] returns true, going back, tapping outside and
/// dragging the sheet down ask first ("Değişiklikler silinsin mi?").
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder content,
  List<Widget> Function(BuildContext context)? actions,
  bool Function()? hasUnsavedChanges,
}) {
  return showGlassLayer<T>(
    context,
    origin: Alignment.bottomCenter,
    builder: (context) => PopScope<T>(
      canPop: hasUnsavedChanges == null,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final leave =
            !hasUnsavedChanges!() ||
            await showGlassDialog(
              context,
              title: Strings.discardTitle,
              confirmLabel: Strings.delete,
            );
        if (leave && navigator.mounted) navigator.pop();
      },
      child: _SheetFrame(
        child: Builder(
          builder: (context) => GlassSheet(
            title: title,
            content: content(context),
            actions: actions?.call(context) ?? const [],
          ),
        ),
      ),
    ),
  );
}

/// Places the sheet at the bottom, keeps it above the keyboard and lets it
/// follow a downward drag.
class _SheetFrame extends StatefulWidget {
  const _SheetFrame({required this.child});

  final Widget child;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame> {
  double _dragged = 0;
  bool _dragging = false;

  /// Drag distance or speed that closes the sheet.
  static const double _closeDistance = AppSizes.topBar;
  static const double _closeVelocity = 700;

  Future<void> _endDrag(DragEndDetails details) async {
    final close =
        _dragged > _closeDistance ||
        details.velocity.pixelsPerSecond.dy > _closeVelocity;
    setState(() => _dragging = false);
    if (close) {
      await Navigator.of(context).maybePop();
      if (!mounted || ModalRoute.of(context)?.isActive != true) return;
    }
    setState(() => _dragged = 0);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final available =
        size.height - keyboard - MediaQuery.viewPaddingOf(context).top;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.orientationOf(context) == Orientation.landscape
                ? AppSizes.sheetMaxWidth
                : double.infinity,
            maxHeight: math.min(
              size.height * AppSizes.sheetMaxHeightFactor,
              available,
            ),
          ),
          child: GestureDetector(
            excludeFromSemantics: true,
            onVerticalDragStart: (_) => setState(() => _dragging = true),
            onVerticalDragUpdate: (details) => setState(
              () => _dragged = math.max(0, _dragged + details.delta.dy),
            ),
            onVerticalDragEnd: _endDrag,
            child: AnimatedContainer(
              duration: _dragging ? Duration.zero : AppMotion.exit(context),
              curve: AppMotion.curve,
              transform: Matrix4.translationValues(0, _dragged, 0),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// `Glass/Sheet`: handle, title, scrolling content and buttons. In landscape
/// the buttons move to a second column. There and above the keyboard, title and
/// buttons scroll with the content. Use [showGlassSheet] to open it.
class GlassSheet extends StatefulWidget {
  const GlassSheet({
    super.key,
    required this.title,
    required this.content,
    this.actions = const [],
  });

  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  State<GlassSheet> createState() => _GlassSheetState();
}

class _GlassSheetState extends State<GlassSheet> {
  /// Keeps a field and its focus while the content moves to another layout.
  final _contentKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    final content = KeyedSubtree(key: _contentKey, child: widget.content);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    // The keyboard already covers the system bar.
    final systemBar = math.max(
      0.0,
      MediaQuery.viewPaddingOf(context).bottom - keyboard,
    );
    final bottom = AppSpacing.s24 + systemBar;

    final heading = Semantics(
      header: true,
      child: Text(widget.title, style: AppText.title),
    );
    final buttons = Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s12,
      children: actions,
    );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.title,
      child: GlassSurface(
        kind: GlassKind.sheet,
        borderRadius: AppRadii.r24Top,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.s16,
            AppSpacing.s12,
            AppSpacing.s16,
            landscape || keyboard > 0 ? 0 : bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.s16,
            children: [
              const Align(alignment: Alignment.centerLeft, child: _Handle()),
              if (landscape || keyboard > 0)
                // Very little height is left, so everything below the handle
                // scrolls together.
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.only(bottom: bottom),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.s16,
                      children: [
                        heading,
                        if (actions.isEmpty || !landscape) ...[
                          content,
                          if (actions.isNotEmpty) buttons,
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: AppSpacing.s16,
                            children: [
                              Expanded(child: content),
                              Expanded(child: buttons),
                            ],
                          ),
                      ],
                    ),
                  ),
                )
              else ...[
                heading,
                Flexible(child: SingleChildScrollView(child: content)),
                if (actions.isNotEmpty) buttons,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.sheetHandleWidth,
      height: AppSizes.sheetHandleHeight,
      decoration: BoxDecoration(
        color: context.colors.textTertiary,
        borderRadius: AppRadii.full,
      ),
    );
  }
}
