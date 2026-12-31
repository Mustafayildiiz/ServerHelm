import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

/// 29. What the app is, its version, the legal texts and the licences.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final secondary = context.colors.textSecondary;
    return AppPage(
      topBar: GlassTopBar.detail(title: 'Hakkında', onBack: onBack),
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
                  'Sunucularını mobilden izle, yetkiyle paylaş.',
                  textAlign: TextAlign.center,
                  style: AppText.callout.copyWith(color: secondary),
                ),
                const SizedBox(height: AppSpacing.s12),
                Text(
                  'Sürüm $appVersion',
                  style: AppText.footnote.copyWith(color: secondary),
                ),
              ],
            ),
          ),
          Text(
            'ServerHelm, ev sunucularını telefondan izlemek ve güvenle paylaşmak için geliştirildi. Sunucuna komut satırı erişimi vermez; yalnızca paylaştığın servisleri, verdiğin yetki kadar yönetir.',
            textAlign: TextAlign.center,
            style: AppText.callout.copyWith(color: secondary),
          ),
        ],
        trailing: [
          ListGroup(
            children: [
              for (final (icon, label) in const [
                (AppIcons.shieldCheck, 'Gizlilik politikası'),
                (AppIcons.fileText, 'Kullanım şartları'),
                (AppIcons.github, 'Kaynak kodu'),
                (AppIcons.scales, 'Açık kaynak lisansları'),
              ])
                SettingRow(icon: icon, label: label, onTap: () {}),
            ],
          ),
        ],
      ),
    );
  }
}
