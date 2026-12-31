import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

/// 28. Answers to common questions, and how to reach support.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.initiallyOpen, required this.onBack});

  final int? initiallyOpen;
  final VoidCallback onBack;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  /// Text between backticks is a command.
  static const _guide = [
    (
      'Sunucumu nasıl eklerim?',
      "Önce sunucuna ServerHelm ajanını kur. Sonra Sunucular'da + düğmesine dokun, sunucuya ad ver. Sunucunda `sudo serverhelm-agent pair` komutunu çalıştır ve çıkan QR kodu okut ya da kodu yaz.",
    ),
    (
      'Servislerim neden görünmüyor?',
      'Ajan yalnızca paylaştığın konteynerleri gösterir. Sunucunda `sudo serverhelm-agent list` ile adları gör, `sudo serverhelm-agent add {ad}` ile ekle.',
    ),
    (
      'Birini nasıl davet ederim?',
      'Sunucunun Üyeler ekranında "Üye davet et"e dokun, rolü seç ve bağlantıyı gönder. Yetkilerini sonra tek tek değiştirebilirsin.',
    ),
    (
      'Davet koduyla nasıl katılırım?',
      'Sunucular\'da + düğmesine dokun, "Davet koduyla katıl"ı seç ve kodu gir.',
    ),
    (
      'Bildirim gelmiyor, ne yapmalıyım?',
      "Telefonun ayarlarında ServerHelm bildirimlerine izin ver. Ayarlar'da uyarı bildirimlerinin açık, sessiz saatin kapalı olduğunu denetle.",
    ),
    (
      'Ajan çevrimdışı görünüyor.',
      'Sunucunun açık ve internete bağlı olduğunu denetle. Sunucunda `sudo serverhelm-agent status` komutu bağlantı durumunu gösterir.',
    ),
  ];

  late int? _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: GlassTopBar.detail(
      title: 'Yardım ve destek',
      onBack: widget.onBack,
    ),
    showsTabBar: false,
    builder: (context, padding) => AppPageColumns(
      padding: padding,
      leading: [
        const SectionHeader('Rehber'),
        ListGroup(
          children: [
            for (final (index, (question, answer)) in _guide.indexed)
              _Question(
                question: question,
                answer: answer,
                isOpen: index == _open,
                onTap: () =>
                    setState(() => _open = index == _open ? null : index),
              ),
          ],
        ),
      ],
      trailing: [
        ListGroup(
          children: [
            SettingRow(
              icon: AppIcons.info,
              label: 'Tanıtımı yeniden izle',
              onTap: () {},
            ),
          ],
        ),
        const SectionHeader('Destek'),
        ListGroup(
          children: [
            SettingRow(
              icon: AppIcons.envelope,
              label: 'E-posta gönder',
              onTap: () {},
            ),
            SettingRow(icon: AppIcons.bug, label: 'Hata bildir', onTap: () {}),
          ],
        ),
        const PageNote(
          "GitHub'daki bildirimler herkese açıktır. Parola, kod, adres veya log paylaşma.",
        ),
      ],
    ),
  );
}

class _Question extends StatelessWidget {
  const _Question({
    required this.question,
    required this.answer,
    required this.isOpen,
    required this.onTap,
  });

  final String question;
  final String answer;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = AppText.callout.copyWith(color: colors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: isOpen,
          child: TappableSurface(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.row),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s4,
                ),
                child: Row(
                  spacing: AppSpacing.s12,
                  children: [
                    Expanded(
                      child: Text(
                        question,
                        style: isOpen ? AppText.bodyStrong : AppText.body,
                      ),
                    ),
                    RotatedBox(
                      quarterTurns: isOpen ? 3 : 1,
                      child: const RowCaret(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (isOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              AppSpacing.s16,
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  for (final (index, part) in answer.split('`').indexed)
                    TextSpan(
                      text: part,
                      style: index.isOdd
                          ? AppText.code.copyWith(color: colors.textPrimary)
                          : null,
                    ),
                ],
              ),
              style: style,
            ),
          ),
      ],
    );
  }
}
