import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/info_providers.dart';
import '../../widgets/widgets.dart';

/// 27. What the app is for, in three pages.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key});

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  static const _pages = Strings.introPages;

  late final _controller = PageController();
  int _page = 0;

  static const _turn = Duration(milliseconds: 250);

  bool get _isLast => _page == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// To the sign-in, or back to the page that opened it.
  void _finish() {
    unawaited(ref.read(introStoreProvider).setSeen());
    goBack(context, fallback: AppRoutes.login);
  }

  void _show(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
    } else {
      unawaited(
        _controller.animateToPage(page, duration: _turn, curve: Curves.easeOut),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final system = MediaQuery.viewPaddingOf(context);
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _show(_page - 1);
      },
      child: AppPage(
        showsTabBar: false,
        builder: (context, _) => Padding(
          padding: EdgeInsets.fromLTRB(
            system.left,
            system.top + AppSpacing.s8,
            system.right,
            system.bottom + (landscape ? AppSpacing.s16 : AppSpacing.s24),
          ),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSizes.touch),
                child: Align(
                  heightFactor: 1,
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.edge,
                    ),
                    child: _isLast
                        ? null
                        : AppLink.trailing(
                            label: Strings.introSkip,
                            onPressed: _finish,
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
                        picture: ExcludeSemantics(
                          child: IgnorePointer(child: _Sample(index)),
                        ),
                        title: page.$1,
                        text: page.$2,
                        landscape: landscape,
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.edge,
                ),
                child: Flex(
                  direction: landscape ? Axis.horizontal : Axis.vertical,
                  mainAxisSize: landscape ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: AppSpacing.s24,
                  children: [
                    ExcludeSemantics(
                      child: PageDots(count: _pages.length, active: _page),
                    ),
                    AppButton(
                      label: _isLast ? Strings.introStart : Strings.introNext,
                      expand: !landscape,
                      onPressed: () => _isLast ? _finish() : _show(_page + 1),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({
    required this.picture,
    required this.title,
    required this.text,
    required this.landscape,
  });

  final Widget picture;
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
                  Expanded(child: picture),
                  Expanded(child: words),
                ],
              )
            : Column(
                spacing: AppSpacing.s32,
                children: [
                  // The title stays where it is from page to page.
                  Container(
                    constraints: const BoxConstraints(minHeight: 208),
                    alignment: Alignment.bottomCenter,
                    child: picture,
                  ),
                  words,
                ],
              ),
      ),
    );
  }
}

/// Parts of the app with made-up values, so that the user knows them later.
class _Sample extends StatelessWidget {
  const _Sample(this.page);

  final int page;

  @override
  Widget build(BuildContext context) => switch (page) {
    0 => const ServerCard.overview(
      name: Strings.sampleServer,
      subtitle: Strings.sampleUptime,
      status: StatusBadge(kind: StatusKind.success, label: 'Çevrimiçi'),
      meters: [(Strings.cpu, 34), (Strings.ram, 61), (Strings.disk, 72)],
      details: [(Strings.temperature, Strings.sampleTemperature)],
    ),
    1 => Column(
      spacing: AppSpacing.s12,
      children: [
        for (final (index, (title, subtitle)) in Strings.sampleAlerts.indexed)
          AlertRow(
            kind: index == 0 ? StatusKind.error : StatusKind.warning,
            severity: '',
            title: title,
            subtitle: subtitle,
          ),
      ],
    ),
    _ => ListGroup(
      children: [
        for (final (name, detail, role) in Strings.sampleMembers)
          MemberRow(
            name: name,
            detail: detail,
            role: role,
            isOwner: role == Strings.roleOwner,
          ),
      ],
    ),
  };
}
