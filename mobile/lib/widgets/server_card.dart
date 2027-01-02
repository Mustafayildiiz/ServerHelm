import 'package:flutter/material.dart';

import '../core/customization.dart';
import '../core/format.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_icon_button.dart';
import 'gauge.dart';
import 'list_group.dart';
import 'meter.dart';
import 'server_mark.dart';
import 'status_badge.dart';

/// `Card/Server`: status icon, name, optional edit button, meters and a note.
class ServerCard extends StatelessWidget {
  const ServerCard({
    super.key,
    required this.name,
    this.subtitle,
    required this.status,
    this.mark,
    this.meters = const [],
    this.isOffline = false,
    this.note,
    this.editLabel,
    this.onEdit,
    this.onTap,
  }) : details = const [],
       noteIcon = null,
       look = CardLook.gauge,
       _isOverview = false;

  /// The card of the overview: its values in the [look] of the user, and [details] below them. In a
  /// higher box these are in the middle of the space that is left. A screen reader gets
  /// one sentence.
  const ServerCard.overview({
    super.key,
    required this.name,
    this.subtitle,
    required this.status,
    this.mark,
    this.meters = const [],
    this.isOffline = false,
    this.details = const [],
    this.note,
    this.noteIcon,
    this.look = CardLook.gauge,
    this.editLabel,
    this.onEdit,
    this.onTap,
  }) : _isOverview = true;

  final String name;

  /// Uptime or the time of the last contact, `null` when the agent never reported.
  final String? subtitle;

  /// Only its icon is drawn; a screen reader says the label.
  final StatusBadge status;

  /// Icon of the user, with the status at its edge.
  final ServerLook? mark;

  /// Label and percentage; an unknown value is shown as "-". Empty for a server whose
  /// agent never reported.
  final List<(String, double?)> meters;

  /// The values are the last known ones, drawn neutral.
  final bool isOffline;

  /// Label, if it needs one, and value.
  final List<(String?, String)> details;
  final String? note;

  /// Fills the place of the gauges, above the [note], when there are no [meters].
  final IconData? noteIcon;

  /// Spoken name of the pencil button, which is shown when [onEdit] is given.
  final String? editLabel;
  final VoidCallback? onEdit;
  final VoidCallback? onTap;
  final CardLook look;
  final bool _isOverview;

  @override
  Widget build(BuildContext context) {
    final secondary = AppText.footnote.copyWith(
      color: context.colors.textSecondary,
    );
    final header = Row(
      spacing: AppSpacing.s12,
      children: [
        Expanded(
          child: _silent(
            Row(
              spacing: AppSpacing.s12,
              children: [
                if (mark case final mark?)
                  ServerMark(mark, status: status)
                else
                  StatusIcon(status),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: AppText.headline),
                      if (subtitle case final subtitle?)
                        Text(subtitle, style: secondary),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (onEdit != null)
          AppIconButton(
            icon: AppIcons.pencil,
            label: editLabel!,
            onPressed: onEdit,
          ),
      ],
    );
    final level = isOffline ? MeterLevel.offline : null;
    Widget side(
      double spacing,
      Widget Function(String label, double? percent) build,
    ) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing,
      children: [
        for (final (label, percent) in meters)
          Expanded(child: build(label, percent)),
      ],
    );
    final values = switch (look) {
      _ when !_isOverview => side(
        AppSpacing.s16,
        (label, percent) =>
            _LabelledMeter(label: label, percent: percent, level: level),
      ),
      CardLook.gauge => side(
        AppSpacing.s4,
        (label, percent) => Gauge(label: label, percent: percent, level: level),
      ),
      CardLook.number => side(
        AppSpacing.s8,
        (label, percent) =>
            _Number(label: label, percent: percent, level: level),
      ),
      CardLook.bar => _Bars(meters, level: level),
    };
    final noteText = switch (note) {
      final note? => Text(note, style: secondary),
      null => null,
    };
    if (!_isOverview) {
      return SurfaceCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.s16,
          children: [header, if (meters.isNotEmpty) values, ?noteText],
        ),
      );
    }
    return SurfaceCard(
      onTap: onTap,
      semanticLabel: _sentence,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.s12,
            children: [header, if (meters.isNotEmpty) _silent(values)],
          ),
          if (details.isNotEmpty || note != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s12),
              child: _silent(
                meters.isEmpty
                    ? _Placeholder(icon: noteIcon, note: note!)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.s8,
                        children: [
                          if (details.isNotEmpty) _Details(details),
                          ?noteText,
                        ],
                      ),
              ),
            ),
          // The same space below as above.
          const SizedBox.shrink(),
        ],
      ),
    );
  }

  /// [_sentence] says it already.
  Widget _silent(Widget child) =>
      _isOverview ? ExcludeSemantics(child: child) : child;

  String get _sentence => [
    name,
    status.label,
    for (final (label, percent) in meters) Strings.spokenValue(label, percent),
    if (subtitle case final subtitle? when subtitle != noValue) subtitle,
    for (final (label, value) in details)
      label == null ? value : '$label $value',
    ?note,
  ].join(', ');
}

/// What a card without gauges shows in their place.
class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon, required this.note});

  final IconData? icon;
  final String note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      spacing: AppSpacing.s12,
      children: [
        if (icon != null)
          Container(
            width: AppSizes.feedbackIcon,
            height: AppSizes.feedbackIcon,
            decoration: BoxDecoration(
              color: colors.raised,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: AppSizes.iconLarge,
              color: colors.textSecondary,
            ),
          ),
        Text(
          note,
          textAlign: TextAlign.center,
          style: AppText.footnote.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }
}

/// Labels and values on one line, or on more where they do not fit.
class _Details extends StatelessWidget {
  const _Details(this.details);

  final List<(String?, String)> details;

  @override
  Widget build(BuildContext context) {
    final label = AppText.footnote.copyWith(
      color: context.colors.textSecondary,
    );
    return Wrap(
      spacing: AppSpacing.s16,
      runSpacing: AppSpacing.s4,
      children: [
        for (final (name, value) in details)
          Text.rich(
            TextSpan(
              children: [
                if (name != null) TextSpan(text: '$name ', style: label),
                TextSpan(text: value),
              ],
            ),
            style: AppText.footnoteStrong.tabular,
          ),
      ],
    );
  }
}

/// The values of [CardLook.bar]: one line each.
class _Bars extends StatelessWidget {
  const _Bars(this.meters, {required this.level});

  final List<(String, double?)> meters;
  final MeterLevel? level;

  @override
  Widget build(BuildContext context) => Table(
    columnWidths: const {
      0: IntrinsicColumnWidth(),
      1: FlexColumnWidth(),
      2: IntrinsicColumnWidth(),
    },
    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
    children: [
      for (final (index, (label, percent)) in meters.indexed)
        TableRow(
          children: [
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 0 : AppSpacing.s8),
              child: Text(
                label,
                style: AppText.footnote.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.s12,
                index == 0 ? 0 : AppSpacing.s8,
                AppSpacing.s12,
                0,
              ),
              child: Meter(percent: percent, level: level),
            ),
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 0 : AppSpacing.s8),
              child: Text(
                formatPercent(percent),
                textAlign: TextAlign.end,
                style: AppText.footnoteStrong.tabular,
              ),
            ),
          ],
        ),
    ],
  );
}

/// One value of [CardLook.number]. A high one has the colour of its level and an icon.
class _Number extends StatelessWidget {
  const _Number({
    required this.label,
    required this.percent,
    required this.level,
  });

  final String label;
  final double? percent;
  final MeterLevel? level;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final level = this.level ?? MeterLevel.fromPercent(percent);
    final isHigh = level == MeterLevel.warning || level == MeterLevel.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppText.footnote.copyWith(color: colors.textSecondary),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            spacing: AppSpacing.s4,
            children: [
              Text(
                formatPercent(percent),
                style: AppText.gauge.tabular.copyWith(
                  color: switch (level) {
                    MeterLevel.offline => colors.textSecondary,
                    _ when isHigh => level.color(colors),
                    _ => colors.textPrimary,
                  },
                ),
              ),
              if (isHigh)
                Icon(
                  AppIcons.warning,
                  size: AppSizes.iconSmall,
                  color: level.color(colors),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LabelledMeter extends StatelessWidget {
  const _LabelledMeter({
    required this.label,
    required this.percent,
    required this.level,
  });

  final String label;
  final double? percent;
  final MeterLevel? level;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The value moves below a label that leaves no room for it.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: AppText.footnote.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            Text(formatPercent(percent), style: AppText.footnoteStrong.tabular),
          ],
        ),
        const SizedBox(height: AppSpacing.s4 + AppSpacing.s4 / 2),
        Meter(percent: percent, level: level),
      ],
    );
  }
}
