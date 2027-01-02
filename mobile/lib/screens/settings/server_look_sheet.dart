import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/customization.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/customization_provider.dart';
import '../../widgets/widgets.dart';

typedef _Draft = ({ServerIcon? icon, AppAccent tint});

/// Lets the user pick the icon and colour of [server] on this phone.
Future<void> editServerLook(
  BuildContext context,
  WidgetRef ref,
  Server server,
) async {
  final notifier = ref.read(customizationProvider.notifier);
  final look = ref.read(customizationProvider).looks[server.id];
  final before = (icon: look?.icon, tint: look?.tint ?? AppAccent.graphite);
  final draft = ValueNotifier<_Draft>(before);
  Widget watch(Widget Function(_Draft draft) build) => ValueListenableBuilder(
    valueListenable: draft,
    builder: (_, value, _) => build(value),
  );
  await showGlassSheet<void>(
    context,
    title: server.name,
    hasUnsavedChanges: () => draft.value != before,
    content: (_) => watch(
      (shown) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.s16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.s8,
            children: [
              const Text(Strings.icon, style: AppText.body),
              Wrap(
                spacing: AppSpacing.s4,
                runSpacing: AppSpacing.s4,
                children: [
                  for (final icon in ServerIcon.values)
                    _IconTile(
                      icon,
                      tint: shown.tint,
                      isSelected: icon == shown.icon,
                      onTap: () =>
                          draft.value = (icon: icon, tint: draft.value.tint),
                    ),
                ],
              ),
            ],
          ),
          AccentRow.onSheet(
            label: Strings.color,
            selected: shown.tint,
            onChanged: (tint) =>
                draft.value = (icon: draft.value.icon, tint: tint),
          ),
          const PageNote(Strings.iconNote),
        ],
      ),
    ),
    actions: (sheet) => [
      watch(
        (shown) => AppButton(
          label: Strings.save,
          onPressed: switch (shown.icon) {
            final icon? => () {
              notifier.setLook(server.id, (icon: icon, tint: shown.tint));
              Navigator.of(sheet).pop();
            },
            null => null,
          },
        ),
      ),
      if (look != null)
        AppButton.secondary(
          label: Strings.removeIcon,
          onPressed: () {
            notifier.setLook(server.id, null);
            Navigator.of(sheet).pop();
          },
        ),
    ],
  );
  // The sheet still shows it while it closes, so it is left to the garbage collector.
}

class _IconTile extends StatelessWidget {
  const _IconTile(
    this.icon, {
    required this.tint,
    required this.isSelected,
    required this.onTap,
  });

  static const _opacity = 0.16;

  final ServerIcon icon;
  final AppAccent tint;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = AppColors.of(Theme.brightnessOf(context), tint).accent;
    return Tappable(
      onTap: onTap,
      semanticLabel: icon.label,
      selected: isSelected,
      inGroup: true,
      borderRadius: AppRadii.r12,
      child: Container(
        width: AppSizes.touch,
        height: AppSizes.touch,
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: _opacity) : colors.raised,
          borderRadius: AppRadii.r12,
          border: isSelected
              ? Border.all(width: AppSizes.focusBorder, color: color)
              : null,
        ),
        child: Icon(
          icon.data,
          color: isSelected ? color : colors.textSecondary,
        ),
      ),
    );
  }
}
