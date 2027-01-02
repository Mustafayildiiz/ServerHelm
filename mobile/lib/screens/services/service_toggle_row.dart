import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// A service to choose, for use inside a `ListGroup`, where only some can be chosen.
class ServiceToggleRow extends StatelessWidget {
  const ServiceToggleRow(
    this.service, {
    super.key,
    required this.isChosen,
    this.isLocked = false,
    this.start = AppSpacing.s16,
    required this.onChanged,
  });

  /// The colour of a switch does not change when it is disabled.
  static const _lockedOpacity = 0.45;

  final Service service;
  final bool isChosen;

  /// Enough others are chosen.
  final bool isLocked;

  /// See [ToggleRow.start].
  final double start;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: isLocked ? _lockedOpacity : 1,
    child: ToggleRow(
      label: service.name,
      description: serviceStatusLabel(service.status),
      value: isChosen,
      start: start,
      onChanged: isLocked ? null : onChanged,
    ),
  );
}
