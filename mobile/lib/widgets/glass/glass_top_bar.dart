import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../app_icon_button.dart';
import '../tappable.dart';
import 'glass_surface.dart';

/// Callback that receives the context of the pressed control, so that a
/// context menu can open next to it.
typedef AnchoredCallback = void Function(BuildContext anchor);

/// `Glass/TopBar`: floating controls on a transparent area, not a strip.
///
/// `AppPage` places it. It extends [AppSizes.topBarOverhang] beyond the content
/// column on both sides, so that the visible circles line up with the content
/// while their touch area stays 48 dp.
class GlassTopBar extends StatelessWidget {
  /// Root screens: search and notifications in one capsule on the right. The
  /// large title belongs to the content.
  const GlassTopBar.root({
    super.key,
    required VoidCallback this.onSearch,
    required VoidCallback this.onNotifications,
    this.hasUnread = false,
  }) : title = null,
       onBack = null,
       onMore = null;

  /// Detail screens: back, centred title and an optional "more" button. The
  /// title stays centred when there is no "more" button.
  const GlassTopBar.detail({
    super.key,
    required String this.title,
    required VoidCallback this.onBack,
    this.onMore,
  }) : onSearch = null,
       onNotifications = null,
       hasUnread = false;

  /// Identity screens: only back. The large title belongs to the content.
  const GlassTopBar.back({super.key, required VoidCallback this.onBack})
    : title = null,
      onMore = null,
      onSearch = null,
      onNotifications = null,
      hasUnread = false;

  final VoidCallback? onSearch;
  final VoidCallback? onNotifications;
  final bool hasUnread;
  final String? title;
  final VoidCallback? onBack;
  final AnchoredCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSizes.topBar,
      child: onBack == null ? _root(context) : _detail(context),
    );
  }

  Widget _root(BuildContext context) {
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: AppSizes.topBarOverhang),
      child: GlassSurface(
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
      ),
    );
  }

  Widget _detail(BuildContext context) {
    return Row(
      spacing: AppSpacing.s8,
      children: [
        _CircleButton(
          icon: AppIcons.caretLeft,
          label: Strings.back,
          onTap: (_) => onBack!(),
        ),
        if (title case final title?)
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppText.headline,
              ),
            ),
          )
        else
          const Spacer(),
        if (onMore case final onMore?)
          _CircleButton(
            icon: AppIcons.dotsThree,
            label: Strings.more,
            onTap: onMore,
          )
        else
          const SizedBox.square(dimension: AppSizes.touch),
      ],
    );
  }
}

/// 44 dp glass circle with 48 dp of touch area.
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
        child: GlassSurface(child: Center(child: Icon(icon))),
      ),
    );
  }
}
