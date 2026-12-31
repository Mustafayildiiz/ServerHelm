import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';
import 'open_outside.dart';

/// 29. What the app is, its version, the legal texts and the licences.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final secondary = context.colors.textSecondary;
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleAbout,
        onBack: () => goBack(context, fallback: AppRoutes.start),
      ),
      showsTabBar: false,
      builder: (context, padding) => AppPageColumns(
        padding: padding,
        leading: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
            child: Column(
              children: [
                const IconTile.brand(),
                const SizedBox(height: AppSpacing.s16),
                const Text(Strings.appName, style: AppText.title),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  Strings.aboutLine,
                  textAlign: TextAlign.center,
                  style: AppText.callout.copyWith(color: secondary),
                ),
                const SizedBox(height: AppSpacing.s12),
                Text(
                  Strings.aboutVersion(appVersion),
                  style: AppText.footnote.copyWith(color: secondary),
                ),
              ],
            ),
          ),
          Text(
            Strings.aboutText,
            textAlign: TextAlign.center,
            style: AppText.callout.copyWith(color: secondary),
          ),
        ],
        trailing: [
          ListGroup(
            children: [
              SettingRow(
                icon: AppIcons.shieldCheck,
                label: Strings.titlePrivacy,
                onTap: () => context.push(AppRoutes.privacy),
              ),
              SettingRow(
                icon: AppIcons.fileText,
                label: Strings.titleTerms,
                onTap: () => context.push(AppRoutes.terms),
              ),
              SettingRow(
                icon: AppIcons.github,
                label: Strings.sourceCode,
                onTap: () => openOutside(context, ref, repositoryAddress),
              ),
              SettingRow(
                icon: AppIcons.scales,
                label: Strings.licenses,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: Strings.appName,
                  applicationVersion: appVersion,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
