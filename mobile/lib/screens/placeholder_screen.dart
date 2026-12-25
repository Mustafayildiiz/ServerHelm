import 'package:flutter/material.dart';

import '../core/routes.dart';
import '../widgets/widgets.dart';

/// Stands in for a detail screen until its work package (M-8) replaces it.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.title,
    required this.parent,
  });

  final String title;

  /// Where "back" leads when the screen was opened by a link.
  final String parent;

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: GlassTopBar.detail(
      title: title,
      onBack: () => goBack(context, fallback: parent),
    ),
    builder: (context, padding) =>
        AppPageColumns(padding: padding, leading: const []),
  );
}
