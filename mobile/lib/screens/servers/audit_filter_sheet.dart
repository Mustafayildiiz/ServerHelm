import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/audit_providers.dart';
import '../../widgets/widgets.dart';

/// The filter sheet of screen 16. Returns the chosen filter, or `null` when the sheet was
/// closed without "Uygula" and "Temizle".
Future<AuditFilter?> showAuditFilterSheet(
  BuildContext context, {
  required String serverId,
  required AuditFilter filter,
}) {
  final chosen = ValueNotifier(filter);
  return showGlassSheet<AuditFilter>(
    context,
    title: Strings.filter,
    content: (_) => _FilterFields(serverId: serverId, chosen: chosen),
    actions: (sheet) => [
      AppButton(
        label: Strings.apply,
        onPressed: () => Navigator.of(sheet).pop(chosen.value),
      ),
      AppButton.secondary(
        label: Strings.clear,
        onPressed: () => Navigator.of(sheet).pop(noAuditFilter),
      ),
    ],
  );
}

class _FilterFields extends ConsumerWidget {
  const _FilterFields({required this.serverId, required this.chosen});

  final String serverId;
  final ValueNotifier<AuditFilter> chosen;

  /// How far back the date picker goes.
  static const _years = 10;

  Future<void> _pickStart(BuildContext context, DateTime now) async {
    final day = await _pick(
      context,
      Strings.filterStart,
      chosen.value.start,
      now,
    );
    if (day == null) return;
    final (start: _, :end, :userId) = chosen.value;
    // A period cannot end before it starts, so the other date moves along.
    chosen.value = (
      start: day,
      end: end != null && end.isBefore(day) ? day : end,
      userId: userId,
    );
  }

  Future<void> _pickEnd(BuildContext context, DateTime now) async {
    final day = await _pick(context, Strings.filterEnd, chosen.value.end, now);
    if (day == null) return;
    final (:start, end: _, :userId) = chosen.value;
    chosen.value = (
      start: start != null && start.isAfter(day) ? day : start,
      end: day,
      userId: userId,
    );
  }

  /// The date picker of the system. Nothing happens after today.
  static Future<DateTime?> _pick(
    BuildContext context,
    String title,
    DateTime? day,
    DateTime now,
  ) {
    final today = DateUtils.dateOnly(now.toLocal());
    return showDatePicker(
      context: context,
      helpText: title,
      cancelText: Strings.cancel,
      // The clock of the phone may have been changed since [day] was chosen.
      initialDate: day != null && day.isAfter(today) ? today : day,
      firstDate: DateTime(today.year - _years),
      lastDate: today,
      currentDate: today,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final users = ref.watch(auditUsersProvider(serverId));
    return ValueListenableBuilder(
      valueListenable: chosen,
      builder: (context, filter, _) {
        Widget date(String label, DateTime? day, VoidCallback onTap) =>
            SettingRow(
              icon: AppIcons.calendar,
              label: label,
              value: day == null ? null : formatDate(day, now),
              onTap: onTap,
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.s16,
          children: [
            ListGroup.onSheet(
              children: [
                date(
                  Strings.filterStart,
                  filter.start,
                  () => _pickStart(context, now),
                ),
                date(
                  Strings.filterEnd,
                  filter.end,
                  () => _pickEnd(context, now),
                ),
              ],
            ),
            if (users.value case final members?) ...[
              const SectionHeader(Strings.filterUser),
              _userChips(members, filter),
            ] else if (users.hasError && !users.isLoading) ...[
              const SectionHeader(Strings.filterUser),
              const FieldError(Strings.membersFailed),
            ],
          ],
        );
      },
    );
  }

  Widget _userChips(List<Member> members, AuditFilter filter) => FilterChipWrap(
    children: [
      for (final (id, name) in [
        (null, Strings.all),
        for (final member in members) (member.userId, member.displayName),
      ])
        AppFilterChip(
          label: name,
          selected: filter.userId == id,
          onTap: () =>
              chosen.value = (start: filter.start, end: filter.end, userId: id),
        ),
    ],
  );
}
