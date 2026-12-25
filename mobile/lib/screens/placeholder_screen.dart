import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/routes.dart';
import '../widgets/widgets.dart';
import 'root_top_bar.dart';

/// Stands in for a screen until its work package (M-7, M-8) replaces it.
class PlaceholderScreen extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPage(
      topBar: switch (_kind) {
        _Kind.root => rootTopBar(context, ref, title: title),
        _Kind.detail => GlassTopBar.detail(
          title: title,
          onBack: () => goBack(context, fallback: parent),
        ),
      },
      builder: (context, padding) => AppPageColumns(
        padding: padding,
        leading: [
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

enum _Kind { root, detail }
