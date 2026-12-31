import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

/// 27. What the app is for, in three pages.
class IntroScreen extends StatefulWidget {
  const IntroScreen({
    super.key,
    this.initialPage = 0,
    this.showsSamples = false,
    required this.onDone,
  });

  final int initialPage;

  /// Parts of the app with sample values instead of an icon.
  final bool showsSamples;
  final VoidCallback onDone;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  static const _pages = [
    (
      AppIcons.hardDrives,
      'Sunucuların cebinde',
      'CPU, RAM, disk ve servislerin durumunu telefonundan gör.',
    ),
    (
      AppIcons.bell,
      'Sorunu ilk sen bil',
      'Bir servis durunca veya sınır aşılınca telefonuna bildirim gelir.',
    ),
    (
      AppIcons.users,
      'Yetki vererek paylaş',
      'Arkadaşlarını davet et, kimin neyi yapabileceğini sen seç.',
    ),
  ];

  late final _controller = PageController(initialPage: widget.initialPage);
  late int _page = widget.initialPage;

  bool get _isLast => _page == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) return widget.onDone();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(_page + 1);
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final system = MediaQuery.viewPaddingOf(context);
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          system.left,
          system.top + AppSpacing.s8,
          system.right,
          system.bottom + (landscape ? AppSpacing.s16 : AppSpacing.s24),
        ),
        child: Column(
          children: [
            SizedBox(
              height: AppSizes.touch,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.edge,
                  ),
                  child: _isLast
                      ? null
                      : AppLink.trailing(
                          label: 'Atla',
                          onPressed: widget.onDone,
                        ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (page) => setState(() => _page = page),
                children: [
                  for (final (index, page) in _pages.indexed)
                    _IntroPage(
                      picture: widget.showsSamples
                          ? ExcludeSemantics(
                              child: IgnorePointer(child: _Sample(index)),
                            )
                          : IconTile.message(page.$1),
                      isWide: widget.showsSamples,
                      title: page.$2,
                      text: page.$3,
                      landscape: landscape,
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.edge),
              child: Flex(
                direction: landscape ? Axis.horizontal : Axis.vertical,
                mainAxisSize: landscape ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: AppSpacing.s24,
                children: [
                  PageDots(count: _pages.length, active: _page),
                  AppButton(
                    label: _isLast ? 'Başla' : 'Devam et',
                    expand: !landscape,
                    onPressed: _next,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({
    required this.picture,
    required this.isWide,
    required this.title,
    required this.text,
    required this.landscape,
  });

  final Widget picture;
  final bool isWide;
  final String title;
  final String text;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: landscape
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      spacing: AppSpacing.s12,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: AppText.largeTitle,
            textAlign: landscape ? null : TextAlign.center,
          ),
        ),
        Text(
          text,
          textAlign: landscape ? null : TextAlign.center,
          style: AppText.body.copyWith(color: context.colors.textSecondary),
        ),
      ],
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.edge,
          vertical: AppSpacing.s8,
        ),
        child: landscape
            ? Row(
                spacing: AppSpacing.s32,
                children: [
                  Expanded(child: isWide ? picture : Center(child: picture)),
                  Expanded(child: words),
                ],
              )
            : Column(
                spacing: AppSpacing.s32,
                children: [
                  // The title stays where it is from page to page.
                  if (isWide)
                    Container(
                      constraints: const BoxConstraints(minHeight: 208),
                      alignment: Alignment.bottomCenter,
                      child: picture,
                    )
                  else
                    picture,
                  words,
                ],
              ),
      ),
    );
  }
}

class _Sample extends StatelessWidget {
  const _Sample(this.page);

  final int page;

  @override
  Widget build(BuildContext context) => switch (page) {
    0 => const ServerCard.overview(
      name: 'Ev Sunucusu',
      subtitle: '12 gün çalışıyor',
      status: StatusBadge(kind: StatusKind.success, label: 'Çevrimiçi'),
      meters: [(Strings.cpu, 34), (Strings.ram, 61), (Strings.disk, 72)],
      details: [(Strings.temperature, '54 °C')],
    ),
    1 => const Column(
      spacing: AppSpacing.s12,
      children: [
        AlertRow(
          kind: StatusKind.error,
          severity: '',
          title: 'nextcloud durdu',
          subtitle: 'Ev Sunucusu, az önce',
        ),
        AlertRow(
          kind: StatusKind.warning,
          severity: '',
          title: 'Disk %88',
          subtitle: 'Ev Sunucusu, 4 dk önce',
        ),
      ],
    ),
    _ => const ListGroup(
      children: [
        MemberRow(
          name: 'Derya Aksoy',
          detail: 'Bütün yetkiler',
          role: Strings.roleOwner,
          isOwner: true,
        ),
        MemberRow(
          name: 'Kerem Demir',
          detail: 'Servisleri yönetir',
          role: Strings.roleOperator,
        ),
        MemberRow(
          name: 'Selin Kaya',
          detail: 'Yalnızca durumu görür',
          role: Strings.roleViewer,
        ),
      ],
    ),
  };
}
