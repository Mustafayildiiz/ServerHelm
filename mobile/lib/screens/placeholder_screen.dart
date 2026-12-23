import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/routes.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../providers/app_providers.dart';
import '../widgets/widgets.dart';

/// Stands in for a screen until its work package (M-3 to M-8) replaces it.
class PlaceholderScreen extends StatelessWidget {
  /// A screen without navigation.
  const PlaceholderScreen.identity({
    super.key,
    required this.title,
    this.links = const {},
  }) : _kind = _Kind.identity,
       parent = AppRoutes.start;

  /// First screen of a destination.
  const PlaceholderScreen.root({
    super.key,
    required this.title,
    this.links = const {},
  }) : _kind = _Kind.root,
       parent = AppRoutes.start;

  const PlaceholderScreen.detail({
    super.key,
    required this.title,
    required this.parent,
  }) : _kind = _Kind.detail,
       links = const {};

  final _Kind _kind;
  final String title;

  /// Where "back" leads when the screen was opened by a link.
  final String parent;

  /// Label and route.
  final Map<String, String> links;

  @override
  Widget build(BuildContext context) {
    return AppPage(
      topBar: switch (_kind) {
        _Kind.identity => null,
        _Kind.root => GlassTopBar.root(
          onSearch: () => context.go(AppRoutes.servers),
          onNotifications: () => context.go(AppRoutes.alerts),
        ),
        _Kind.detail => GlassTopBar.detail(
          title: title,
          onBack: () => goBack(context, fallback: parent),
        ),
      },
      builder: (context, padding) => ListView(
        padding: padding,
        children: [
          if (_kind != _Kind.detail) Text(title, style: AppText.largeTitle),
          for (final MapEntry(key: label, value: route) in links.entries)
            TextButton(
              onPressed: () => context.push(route),
              child: Text(label),
            ),
        ],
      ),
    );
  }
}

enum _Kind { identity, root, detail }

/// Takes the stored invite code over like the real screen will (M-6). Otherwise every
/// start would lead here.
class InvitePlaceholderScreen extends ConsumerStatefulWidget {
  const InvitePlaceholderScreen({super.key});

  @override
  ConsumerState<InvitePlaceholderScreen> createState() =>
      _InvitePlaceholderScreenState();
}

class _InvitePlaceholderScreenState
    extends ConsumerState<InvitePlaceholderScreen> {
  String? _code;

  @override
  void initState() {
    super.initState();
    // Also for a second link while the screen is open.
    ref.listenManual(inviteCodeProvider, fireImmediately: true, (_, code) {
      if (code == null) return;
      _code = code;
      // Providers must not change while widgets are built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {});
        ref.read(appLinksProvider).clearInviteCode();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleAcceptInvite,
        onBack: () => goBack(context, fallback: AppRoutes.home),
      ),
      builder: (context, padding) => ListView(
        padding: padding,
        children: [if (_code case final code?) Text(code, style: AppText.code)],
      ),
    );
  }
}
