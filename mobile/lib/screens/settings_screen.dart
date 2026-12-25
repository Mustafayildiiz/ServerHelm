import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/strings.dart';
import '../providers/appearance_provider.dart';
import '../widgets/widgets.dart';
import 'root_top_bar.dart';

/// 17. Settings. For now only "Görünüm"; the profile, notifications and the account come
/// with M-7.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    topBar: rootTopBar(context, ref, title: Strings.navSettings),
    builder: (context, padding) => AppPageColumns(
      padding: padding,
      leading: const [SectionHeader(Strings.appearance), AppearanceSection()],
      // Keeps the section in the left column in landscape (docs/17, 17).
      trailing: AppPage.hasHeaderRow(context)
          ? const [SizedBox.shrink()]
          : const [],
    ),
  );
}

/// The look of the app on this phone. Every choice applies at once.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    return ListGroup(
      children: [
        ThemeRow(selected: appearance.theme, onChanged: notifier.setTheme),
        AccentRow(selected: appearance.accent, onChanged: notifier.setAccent),
        ToggleRow(
          label: Strings.glassEffect,
          description: Strings.glassEffectText,
          value: appearance.glass,
          onChanged: notifier.setGlass,
        ),
        // Shows the choice of the user, also while the phone removes animations.
        ToggleRow(
          label: Strings.animations,
          description: Strings.animationsText,
          value: appearance.motion,
          onChanged: notifier.setMotion,
        ),
      ],
    );
  }
}
