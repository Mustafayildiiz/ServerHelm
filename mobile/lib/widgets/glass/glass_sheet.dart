import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../keyboard_space.dart';
import 'glass_dialog.dart';
import 'glass_route.dart';
import 'glass_surface.dart';

/// Opens a [GlassSheet]. Close it with `Navigator.of(context).pop(result)`.
///
/// While [hasUnsavedChanges] returns true, going back, tapping outside and
/// dragging the sheet down ask first ("Değişiklikler silinsin mi?").
///
/// The sheet slides in as one finished picture: [content] and [actions] run once and
/// not during the movement. Give a field no `autofocus`: the keyboard would come up in
/// the middle of it.
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder content,
  List<Widget> Function(BuildContext context)? actions,
  bool Function()? hasUnsavedChanges,
}) {
  return showSlidingLayer<T>(
    context,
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
/// follow a downward drag. Opening, dragging and the keyboard only move the sheet.
class _SheetFrame extends StatefulWidget {
  const _SheetFrame({required this.child});

  final Widget child;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame>
    with SingleTickerProviderStateMixin {
  /// How far the sheet is dragged down, in dp.
  late final _dragged = AnimationController.unbounded(vsync: this);

  /// Drag distance or speed that closes the sheet.
  static const double _closeDistance = AppSizes.topBar;
  static const double _closeVelocity = 700;

  @override
  void dispose() {
    _dragged.dispose();
    super.dispose();
  }

  Future<void> _endDrag(DragEndDetails details) async {
    final close =
        _dragged.value > _closeDistance ||
        details.velocity.pixelsPerSecond.dy > _closeVelocity;
    if (close) {
      await Navigator.of(context).maybePop();
      if (!mounted || ModalRoute.of(context)?.isActive != true) return;
    }
    final back = AppMotion.of(context, AppMotion.exitDuration);
    if (back == Duration.zero) {
      _dragged.value = 0;
    } else {
      _dragged.animateTo(0, duration: back, curve: AppMotion.curve).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top),
      child: AboveKeyboard(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  MediaQuery.orientationOf(context) == Orientation.landscape
                  ? AppSizes.sheetMaxWidth
                  : double.infinity,
              maxHeight: height * AppSizes.sheetMaxHeightFactor,
            ),
            child: GestureDetector(
              excludeFromSemantics: true,
              onVerticalDragStart: (_) => _dragged.stop(),
              onVerticalDragUpdate: (details) => _dragged.value = math.max(
                0,
                _dragged.value + details.delta.dy,
              ),
              onVerticalDragEnd: _endDrag,
              child: AnimatedBuilder(
                animation: _dragged,
                builder: (context, child) => Transform.translate(
                  offset: Offset(0, _dragged.value),
                  child: child,
                ),
                child: SheetSlide(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `Glass/Sheet`: handle, title, content and buttons, opaque like a card. In landscape
/// the buttons move to a second column. What does not fit scrolls below the handle. Use
/// [showGlassSheet] to open it.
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
  /// Keeps a field and its focus when the phone is turned.
  final _contentKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final actions = widget.actions;
    final content = KeyedSubtree(key: _contentKey, child: widget.content);
    final buttons = Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s12,
      children: actions,
    );
    final sideBySide =
        actions.isNotEmpty &&
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.title,
      child: FloatingSurface(
        color: colors.surface,
        shadow: AppShadows.sheet(colors),
        borderRadius: AppRadii.r24Top,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s16,
            AppSpacing.s12,
            AppSpacing.s16,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.s16,
            children: [
              const Align(alignment: Alignment.centerLeft, child: _Handle()),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(widget.title, style: AppText.title),
                      ),
                      const SizedBox(height: AppSpacing.s16),
                      if (sideBySide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: AppSpacing.s16,
                          children: [
                            Expanded(child: content),
                            Expanded(child: buttons),
                          ],
                        )
                      else ...[
                        content,
                        if (actions.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.s16),
                          buttons,
                        ],
                      ],
                      const SizedBox(height: AppSpacing.s24),
                      const SystemBarSpace(),
                    ],
                  ),
                ),
              ),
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
