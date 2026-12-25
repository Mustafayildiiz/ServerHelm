import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/alert_providers.dart';
import '../../providers/form_notifier.dart';
import '../../providers/service_providers.dart';
import '../../services/api_exception.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// The sheets "Kural ekle" and "Kuralı düzenle" of screen 10, and deleting a rule.
mixin RuleSheets<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  // They live here because the sheet still shows them while it closes.
  final _threshold = TextEditingController();
  final _duration = TextEditingController();
  late final _draft = _RuleDraft(_threshold, _duration);

  /// Loads the rules of the servers again.
  void reloadRules();

  @override
  void dispose() {
    _draft.dispose();
    _threshold.dispose();
    _duration.dispose();
    super.dispose();
  }

  /// [servers] are those that the user may add a rule to.
  Future<void> addRule(List<Server> servers) =>
      _open(null, servers, AlertKind.cpu.defaultsFor(servers.first.id));

  Future<void> editRule(AlertRule rule) async {
    final delete = await _open(rule, const [], ruleValuesOf(rule));
    // The dialog opens on the page, after the sheet has closed.
    if (delete && mounted) await _delete(rule);
  }

  /// Returns whether the user wants to delete the rule.
  Future<bool> _open(
    AlertRule? rule,
    List<Server> servers,
    RuleValues initial,
  ) async {
    _draft.values = initial;
    final delete = await showGlassSheet<bool>(
      context,
      title: rule == null ? Strings.addRule : Strings.editRule,
      hasUnsavedChanges: () => _draft.values != initial,
      content: (sheet) => _RuleForm(
        rule: rule,
        servers: servers,
        draft: _draft,
        onSubmitted: () => _save(sheet, rule),
      ),
      actions: (sheet) => [
        Consumer(
          builder: (_, ref, _) {
            final form = ref.watch(saveRuleProvider(rule));
            return SubmitButton(
              label: Strings.save,
              busy: form.busy,
              wait: form.wait,
              onPressed: () => _save(sheet, rule),
            );
          },
        ),
        if (rule != null)
          Consumer(
            builder: (_, ref, _) => AppButton.quietDanger(
              label: Strings.deleteRule,
              onPressed: ref.watch(saveRuleProvider(rule)).busy
                  ? null
                  : () => Navigator.of(sheet).pop(true),
            ),
          ),
      ],
    );
    return delete ?? false;
  }

  Future<void> _save(BuildContext sheet, AlertRule? rule) async {
    final form = ref.read(saveRuleProvider(rule).notifier);
    try {
      if (!await form.submit(_draft.values)) {
        if (sheet.mounted) showFirstError(sheet);
        return;
      }
      if (sheet.mounted) {
        Navigator.of(sheet).pop();
      } else if (mounted) {
        // Closed in the meantime: the list was not told.
        reloadRules();
      }
      if (mounted) showGlassSnackbar(context, Strings.ruleSaved);
    } on ApiException catch (error) {
      // The permission, the server or the rule is gone. The sheet would cover the
      // message.
      if (sheet.mounted) Navigator.of(sheet).pop();
      if (mounted) showChangeError(context, error, reload: reloadRules);
    }
  }

  Future<void> _delete(AlertRule rule) async {
    final confirmed = await showGlassDialog(
      context,
      title: Strings.deleteRuleTitle,
      message: Strings.deleteRuleText,
      confirmLabel: Strings.delete,
    );
    if (!confirmed || !mounted) return;
    // Nothing on the screen shows it, but it has to live as long as the request.
    final provider = deleteRuleProvider(rule);
    final alive = ref.listenManual(provider, (_, _) {});
    try {
      final deleted = await showChangeResult(
        context,
        ref.read(provider.notifier).submit(null),
        reload: reloadRules,
      );
      if (deleted && mounted) showGlassSnackbar(context, Strings.ruleDeleted);
    } finally {
      alive.close();
    }
  }
}

/// The values of the open sheet.
class _RuleDraft extends ChangeNotifier {
  _RuleDraft(this.threshold, this.duration);

  final TextEditingController threshold;
  final TextEditingController duration;
  late RuleValues _values;

  RuleValues get values => (
    serverId: _values.serverId,
    kind: _values.kind,
    serviceId: _values.serviceId,
    operator: _values.operator,
    threshold: threshold.text.trim(),
    duration: duration.text.trim(),
    severity: _values.severity,
  );

  set values(RuleValues values) {
    _values = values;
    threshold.text = values.threshold;
    duration.text = values.duration;
    notifyListeners();
  }

  /// Changes a choice. The texts and the server stay as they are.
  void choose({
    ({String? id})? service,
    AlertOperator? operator,
    AlertSeverity? severity,
  }) {
    final old = _values;
    _values = (
      serverId: old.serverId,
      kind: old.kind,
      serviceId: service == null ? old.serviceId : service.id,
      operator: operator ?? old.operator,
      threshold: old.threshold,
      duration: old.duration,
      severity: severity ?? old.severity,
    );
    notifyListeners();
  }
}

class _RuleForm extends ConsumerWidget {
  const _RuleForm({
    required this.rule,
    required this.servers,
    required this.draft,
    required this.onSubmitted,
  });

  final AlertRule? rule;
  final List<Server> servers;
  final _RuleDraft draft;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(saveRuleProvider(rule));
    final notifier = ref.read(saveRuleProvider(rule).notifier);
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) => _fields(form, (change, field) {
        change?.call();
        notifier
          ..change(draft.values, RuleFields.form)
          ..change(draft.values, field);
      }),
    );
  }

  Widget _fields(
    FormStatus form,
    void Function(VoidCallback? change, String field) changed,
  ) {
    final values = draft.values;
    final kind = values.kind;
    final isNew = rule == null;

    VoidCallback? choose(VoidCallback change) =>
        form.busy ? null : () => changed(change, RuleFields.form);

    AppTextField number(
      String label,
      TextEditingController controller,
      String field, {
      required bool isLast,
    }) => AppTextField(
      label: label,
      controller: controller,
      enabled: !form.busy,
      error: form.errors[field],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
      textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
      onChanged: (_) => changed(null, field),
      onSubmitted: isLast ? (_) => onSubmitted() : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s16,
      children: [
        if (isNew && servers.length > 1)
          _Choice(
            label: Strings.ruleServer,
            child: FilterChipWrap(
              children: [
                for (final server in servers)
                  AppFilterChip(
                    label: server.name,
                    selected: server.id == values.serverId,
                    onTap: choose(
                      () => draft.values = (
                        serverId: server.id,
                        kind: kind,
                        // It belongs to the other server.
                        serviceId: null,
                        operator: values.operator,
                        threshold: values.threshold,
                        duration: values.duration,
                        severity: values.severity,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (isNew)
          _Choice(
            label: Strings.ruleKind,
            child: FilterChipWrap(
              children: [
                for (final other in alertKinds)
                  AppFilterChip(
                    label: alertKindLabel(other),
                    selected: other == kind,
                    onTap: choose(() {
                      // Another tap must not undo what was typed.
                      if (other == kind) return;
                      draft.values = other.defaultsFor(values.serverId);
                    }),
                  ),
              ],
            ),
          ),
        if (isNew && kind == AlertKind.serviceDown)
          _Choice(
            label: Strings.ruleService,
            child: _ServiceChips(
              serverId: values.serverId,
              selected: values.serviceId,
              onSelected: form.busy
                  ? null
                  : (id) => changed(
                      () => draft.choose(service: (id: id)),
                      RuleFields.form,
                    ),
            ),
          ),
        if (kind.isMetric) ...[
          _Choice(
            label: Strings.ruleCondition,
            child: Segment<AlertOperator>(
              options: const {
                AlertOperator.above: Strings.ruleAbove,
                AlertOperator.below: Strings.ruleBelow,
              },
              selected: values.operator,
              onChanged: form.busy
                  ? null
                  : (operator) => changed(
                      () => draft.choose(operator: operator),
                      RuleFields.form,
                    ),
            ),
          ),
          number(
            Strings.ruleThreshold(kind == AlertKind.temp ? '°C' : '%'),
            draft.threshold,
            RuleFields.threshold,
            isLast: false,
          ),
        ],
        number(
          kind.durationUnit == 1 ? Strings.ruleSeconds : Strings.ruleMinutes,
          draft.duration,
          RuleFields.duration,
          isLast: true,
        ),
        _Choice(
          label: Strings.ruleSeverity,
          child: Segment<AlertSeverity>(
            options: {
              for (final severity in [
                AlertSeverity.warning,
                AlertSeverity.critical,
              ])
                severity: severityLabel(severity).$2,
            },
            selected: values.severity,
            onChanged: form.busy
                ? null
                : (severity) => changed(
                    () => draft.choose(severity: severity),
                    RuleFields.form,
                  ),
          ),
        ),
        if (form.errors[RuleFields.form] case final error?) FieldError(error),
      ],
    );
  }
}

/// "Tüm servisler" and the services of the server.
class _ServiceChips extends ConsumerWidget {
  const _ServiceChips({
    required this.serverId,
    required this.selected,
    required this.onSelected,
  });

  final String serverId;

  /// `null` for all services.
  final String? selected;
  final ValueChanged<String?>? onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(
      servicesProvider((serverId: serverId, query: allServices)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s8,
      children: [
        FilterChipWrap(
          children: [
            for (final (id, name) in [
              (null, Strings.ruleAllServices),
              for (final service in services.value ?? const <Service>[])
                (service.id, service.name),
            ])
              AppFilterChip(
                label: name,
                selected: id == selected,
                onTap: onSelected == null ? null : () => onSelected!(id),
              ),
          ],
        ),
        if (services.hasError && !services.hasValue)
          const FieldError(Strings.servicesFailed),
      ],
    );
  }
}

/// A choice with the same label as a text field.
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: label,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: child is Segment ? AppSpacing.s8 : AppSpacing.s4,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: AppText.footnoteStrong.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
        child,
      ],
    ),
  );
}
