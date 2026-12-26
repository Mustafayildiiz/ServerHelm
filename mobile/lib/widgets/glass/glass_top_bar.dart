import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../app_icon_button.dart';
import '../tappable.dart';
import 'glass_surface.dart';

/// Callback that receives the context of the pressed control, so that a
/// context menu can open next to it.
typedef AnchoredCallback = void Function(BuildContext anchor);

/// A button at the end of the top bar with another meaning than "more".
typedef TopBarButton = ({IconData icon, String label, VoidCallback onPressed});

/// `Glass/TopBar`: floating controls on a transparent area, not a strip.
///
/// `AppPage` places it, in landscape as part of a [GlassHeaderRow]. In portrait it
/// extends [AppSizes.topBarOverhang] beyond the content column on both sides, so that
/// the visible circles line up with the content while their touch area stays 48 dp.
class GlassTopBar extends StatelessWidget {
  /// Root screens: search and notifications in one capsule on the right. In portrait
  /// the large title belongs to the content; `AppPageColumns` and `AppPageList` add it.
  const GlassTopBar.root({
    super.key,
    required String this.title,
    required VoidCallback this.onSearch,
    required VoidCallback this.onNotifications,
    this.hasUnread = false,
  }) : onBack = null,
       onMore = null,
       subtitle = null,
       button = null;

  /// Detail screens: back, centred title and an optional "more" button, or another
  /// [button] instead. The title stays centred when there is neither.
  ///
  /// The [subtitle] is only for portrait. In landscape it is the tool of the page.
  const GlassTopBar.detail({
    super.key,
    required String this.title,
    required VoidCallback this.onBack,
    this.subtitle,
    this.onMore,
    this.button,
  }) : assert(onMore == null || button == null),
       onSearch = null,
       onNotifications = null,
       hasUnread = false;

  /// Identity screens: only back. The large title belongs to the content.
  const GlassTopBar.back({super.key, required VoidCallback this.onBack})
    : title = null,
      subtitle = null,
      onMore = null,
      button = null,
      onSearch = null,
      onNotifications = null,
      hasUnread = false;

  final VoidCallback? onSearch;
  final VoidCallback? onNotifications;
  final bool hasUnread;
  final String? title;
  final String? subtitle;
  final VoidCallback? onBack;
  final AnchoredCallback? onMore;
  final TopBarButton? button;

  bool get isRoot => onBack == null;

  /// Whether a round button ends the bar.
  bool get hasEndButton => onMore != null || button != null;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSizes.topBar,
      child: isRoot
          ? Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: AppSizes.topBarOverhang),
              child: _capsule(context),
            )
          : Row(
              spacing: AppSpacing.s8,
              children: [
                _back(),
                if (title case final title?)
                  Expanded(child: _centredTitle(context, title))
                else
                  const Spacer(),
                _end() ?? const SizedBox.square(dimension: AppSizes.touch),
              ],
            ),
    );
  }

  Widget _back() => _CircleButton(
    icon: AppIcons.caretLeft,
    label: Strings.back,
    onTap: (_) => onBack!(),
  );

  Widget? _end() => switch ((onMore, button)) {
    (final onMore?, _) => _CircleButton(
      icon: AppIcons.dotsThree,
      label: Strings.more,
      onTap: onMore,
    ),
    (_, final button?) => _CircleButton(
      icon: button.icon,
      label: button.label,
      onTap: (_) => button.onPressed(),
    ),
    _ => null,
  };

  Widget _centredTitle(BuildContext context, String title) {
    final subtitle = this.subtitle;
    if (subtitle == null) {
      return _Title(
        title,
        style: AppText.headline,
        textAlign: TextAlign.center,
      );
    }
    // Both lines are a little lower than usual, or they would not fit into the bar with
    // the largest text.
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(
          title,
          style: AppText.headline.copyWith(
            height: _titleLine / AppText.headline.fontSize!,
          ),
          textAlign: TextAlign.center,
        ),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppText.footnote.copyWith(
            height: _subtitleLine / AppText.footnote.fontSize!,
            color: context.colors.textSecondary,
          ),
        ),
      ],
    );
  }

  static const double _titleLine = 23;
  static const double _subtitleLine = 19;

  Widget _capsule(BuildContext context) => FloatingSurface(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tappable(
          onTap: onSearch,
          semanticLabel: Strings.search,
          child: const Icon(AppIcons.search),
        ),
        Tappable(
          onTap: onNotifications,
          semanticLabel: hasUnread
              ? Strings.notificationsUnread
              : Strings.notifications,
          child: IconWithDot(
            icon: AppIcons.bell,
            dotColor: hasUnread ? context.colors.error : null,
          ),
        ),
      ],
    ),
  );
}

/// The fixed row at the top of a screen in landscape: back, title, the tool of the
/// page, its main button and the buttons of the top bar.
class GlassHeaderRow extends StatelessWidget {
  const GlassHeaderRow({super.key, required this.bar, this.tool, this.action});

  final GlassTopBar bar;

  /// Search field, segment or a short note. It gets at least 160 dp; a long title is
  /// cut instead.
  final Widget? tool;
  final Widget? action;

  static const double _minTool = 160;

  @override
  Widget build(BuildContext context) {
    final title = _Title(
      bar.title!,
      style: bar.isRoot ? AppText.title : AppText.section,
    );
    return SizedBox(
      height: AppSizes.topBar,
      child: Row(
        children: [
          if (!bar.isRoot) ...[
            bar._back(),
            const SizedBox(width: AppSpacing.s12 - AppSizes.topBarOverhang),
          ],
          Expanded(
            child: switch (tool) {
              null => title,
              final tool => LayoutBuilder(
                builder: (context, constraints) => Row(
                  spacing: AppSpacing.s12,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(
                          0,
                          constraints.maxWidth - _minTool - AppSpacing.s12,
                        ),
                      ),
                      child: title,
                    ),
                    Expanded(child: tool),
                  ],
                ),
              ),
            },
          ),
          if (action case final action?) ...[
            const SizedBox(width: AppSpacing.s12),
            action,
          ],
          if (bar.isRoot) ...[
            const SizedBox(width: AppSpacing.s12),
            bar._capsule(context),
          ] else if (bar._end() case final end?) ...[
            const SizedBox(width: AppSpacing.s12 - AppSizes.topBarOverhang),
            end,
          ],
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {required this.style, this.textAlign});

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: style,
    ),
  );
}

/// 44 dp circle with 48 dp of touch area.
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final AnchoredCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tappable(
      onTap: () => onTap(context),
      semanticLabel: label,
      child: SizedBox.square(
        dimension: AppSizes.topBarCircle,
        child: FloatingSurface(child: Center(child: Icon(icon))),
      ),
    );
  }
}
