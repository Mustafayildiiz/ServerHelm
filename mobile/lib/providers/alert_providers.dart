import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/strings.dart';
import '../models/models.dart';
import '../services/api_exception.dart';
import 'app_providers.dart';
import 'form_notifier.dart';
import 'paged_list.dart';
import 'server_providers.dart';

// 11. Alerts.

/// The alerts of all servers with this status, newest first.
final alertsProvider = AsyncNotifierProvider.autoDispose
    .family<AlertList, PagedList<Alert>, AlertStatus>(AlertList.new);

class AlertList extends PagedNotifier<Alert> {
  AlertList(this._status);

  final AlertStatus _status;

  @override
  Future<PagedList<Alert>> build() {
    ref.watch(repositoriesProvider);
    return loadFirstPage();
  }

  @override
  Future<Paged<Alert>> load({String? cursor, int? limit}) => ref
      .read(repositoriesProvider)
      .alerts
      .alerts(statuses: {_status}, cursor: cursor, limit: limit);

  @override
  String idOf(Alert item) => item.id;

  /// Takes the changed [alert] out, or loads the list again when it belongs here now.
  void put(Alert alert) {
    if (alert.status == _status) {
      refresh().ignore();
      return;
    }
    change(
      (alerts) => [
        for (final old in alerts)
          if (old.id != alert.id) old,
      ],
    );
  }
}

/// What a change of an alert or a rule may have changed besides the alert itself: the
/// numbers and states on the other screens. Those that are open load again.
void reloadAlertSummaries(Ref ref) {
  ref
    ..invalidate(latestAlertsProvider)
    ..invalidate(serversProvider)
    ..invalidate(serverProvider);
}

// 24. Detail.

final alertProvider = AsyncNotifierProvider.autoDispose
    .family<AlertDetail, Alert, String>(AlertDetail.new);

class AlertDetail extends AsyncNotifier<Alert> {
  AlertDetail(this._id);

  final String _id;

  @override
  Future<Alert> build() => ref.watch(repositoriesProvider).alerts.alert(_id);

  void put(Alert alert) => state = AsyncData(alert);
}

/// The chart of [alert]: the shortest range that still shows its start (docs/17, 24).
/// `null` for a kind without a chart and for an alert that is too old.
MetricsRange? chartRangeOf(Alert alert, DateTime now) {
  if (!alert.kind.isMetric) return null;
  final age = now.difference(alert.openedAt);
  for (final range in MetricsRange.values) {
    if (age < range.length) return range;
  }
  return null;
}

enum AlertAction { acknowledge, resolve }

/// Acknowledges or resolves the alert with this id.
final alertActionProvider = NotifierProvider.autoDispose
    .family<AlertChanger, FormStatus, String>(AlertChanger.new);

class AlertChanger extends FormNotifier<AlertAction> {
  AlertChanger(this._id);

  final String _id;

  /// Which button is busy.
  AlertAction? running;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(AlertAction action) async {
    running = action;
    final alerts = ref.read(repositoriesProvider).alerts;
    final alert = await switch (action) {
      AlertAction.acknowledge => alerts.acknowledge(_id),
      AlertAction.resolve => alerts.resolve(_id),
    };
    if (!ref.mounted) return;
    for (final status in AlertStatus.values) {
      final list = alertsProvider(status);
      if (ref.read(list.exists)) ref.read(list.notifier).put(alert);
    }
    final shown = alertProvider(_id);
    if (ref.read(shown.exists)) ref.read(shown.notifier).put(alert);
    reloadAlertSummaries(ref);
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

// 10. Rules.

/// Names of the form fields in docs/11.
abstract final class RuleFields {
  static const threshold = 'threshold';
  static const duration = 'duration_s';

  /// For a message that belongs to none of them. A sheet covers snackbars.
  static const form = '';
}

final rulesProvider = AsyncNotifierProvider.autoDispose
    .family<AlertRules, List<AlertRule>, String>(AlertRules.new);

class AlertRules extends AsyncNotifier<List<AlertRule>> {
  AlertRules(this._serverId);

  final String _serverId;

  @override
  Future<List<AlertRule>> build() =>
      ref.watch(repositoriesProvider).alerts.rules(_serverId);

  /// Shows a new or changed rule without loading the list again.
  void put(AlertRule rule) => _change(
    (rules) => rules.any((old) => old.id == rule.id)
        ? [for (final old in rules) old.id == rule.id ? rule : old]
        : [...rules, rule],
  );

  void drop(String id) => _change(
    (rules) => [
      for (final rule in rules)
        if (rule.id != id) rule,
    ],
  );

  void _change(List<AlertRule> Function(List<AlertRule> rules) change) {
    if (state.value case final rules?) state = AsyncData(change(rules));
  }
}

/// Switches the rule with this id on or off.
final toggleRuleProvider = NotifierProvider.autoDispose
    .family<RuleToggler, FormStatus, String>(RuleToggler.new);

class RuleToggler extends FormNotifier<bool> {
  RuleToggler(this._id);

  final String _id;

  /// What the switch shows while the request runs. After an error it goes back.
  bool wanted = false;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(bool enabled) async {
    wanted = enabled;
    final rule = await ref
        .read(repositoriesProvider)
        .alerts
        .updateRule(_id, AlertRuleChanges(enabled: enabled));
    if (!ref.mounted) return;
    ref.read(rulesProvider(rule.serverId).notifier).put(rule);
    reloadAlertSummaries(ref);
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

/// What the sheet of a rule holds. [threshold] and [duration] are as typed, the second
/// one in the unit of [kind].
typedef RuleValues = ({
  String serverId,
  AlertKind kind,
  String? serviceId,
  AlertOperator operator,
  String threshold,
  String duration,
  AlertSeverity severity,
});

/// Limits and defaults of a kind (docs/18, Alan doğrulama; docs/moduller, Varsayılan
/// kurallar).
extension AlertKindRules on AlertKind {
  ({int min, int max})? get thresholdRange => switch (this) {
    _ when !isMetric => null,
    AlertKind.temp => (min: 1, max: 120),
    _ => (min: 1, max: 100),
  };

  ({int min, int max}) get durationRange => switch (this) {
    AlertKind.agentOffline => (min: 90, max: 3600),
    AlertKind.serviceDown => (min: 10, max: 3600),
    _ => (min: 60, max: 3600),
  };

  /// Seconds in one unit of the field for the duration.
  int get durationUnit => this == AlertKind.serviceDown ? 1 : 60;

  /// The message for a duration outside of [durationRange], in the unit of the field.
  String get durationError => Strings.errorDuration(
    formatNumber(durationRange.min / durationUnit),
    formatNumber(durationRange.max / durationUnit),
    durationUnit == 1 ? Strings.unitSeconds : Strings.unitMinutes,
  );

  /// The values of a new rule.
  RuleValues defaultsFor(String serverId) {
    final (threshold, seconds, severity) = switch (this) {
      AlertKind.mem => (85, 300, AlertSeverity.warning),
      AlertKind.disk => (90, 300, AlertSeverity.critical),
      AlertKind.temp => (75, 300, AlertSeverity.warning),
      AlertKind.agentOffline => (null, 120, AlertSeverity.critical),
      AlertKind.serviceDown => (null, 10, AlertSeverity.critical),
      AlertKind.cpu || AlertKind.unknown => (90, 300, AlertSeverity.warning),
    };
    return (
      serverId: serverId,
      kind: this,
      serviceId: null,
      operator: AlertOperator.above,
      threshold: threshold == null ? '' : '$threshold',
      duration: formatNumber(seconds / durationUnit),
      severity: severity,
    );
  }
}

/// The values of [rule] for its sheet.
RuleValues ruleValuesOf(AlertRule rule) => (
  serverId: rule.serverId,
  kind: rule.kind,
  serviceId: rule.serviceId,
  operator: rule.operator ?? AlertOperator.above,
  threshold: switch (rule.threshold) {
    null => '',
    final threshold => formatNumber(threshold),
  },
  duration: formatNumber(rule.durationSeconds / rule.kind.durationUnit),
  severity: rule.severity,
);

/// Creates a rule, or changes the given one.
final saveRuleProvider = NotifierProvider.autoDispose
    .family<RuleSaver, FormStatus, AlertRule?>(RuleSaver.new);

class RuleSaver extends FormNotifier<RuleValues> {
  RuleSaver(this._rule);

  /// `null` for a new rule.
  final AlertRule? _rule;

  @override
  Set<String> get fields => const {RuleFields.threshold, RuleFields.duration};

  /// Whole seconds, `null` for no number.
  static int? _seconds(RuleValues values) =>
      switch (parseNumber(values.duration)) {
        null => null,
        final duration => (duration * values.kind.durationUnit).round(),
      };

  @override
  Map<String, String> validate(RuleValues values) {
    final threshold = parseNumber(values.threshold);
    final seconds = _seconds(values);
    final duration = values.kind.durationRange;
    return {
      if (values.kind.thresholdRange case (:final min, :final max)
          when threshold == null || threshold < min || threshold > max)
        RuleFields.threshold: Strings.errorThreshold(min, max),
      if (seconds == null || seconds < duration.min || seconds > duration.max)
        RuleFields.duration: values.kind.durationError,
    };
  }

  @override
  Future<void> send(RuleValues values) async {
    final alerts = ref.read(repositoriesProvider).alerts;
    final isMetric = values.kind.isMetric;
    final AlertRule saved;
    if (_rule case final rule?) {
      // Only what was changed. A stored value may have more decimals than the field.
      final old = ruleValuesOf(rule);
      saved = await alerts.updateRule(
        rule.id,
        AlertRuleChanges(
          threshold: isMetric && values.threshold != old.threshold
              ? parseNumber(values.threshold)
              : null,
          operator: isMetric && values.operator != old.operator
              ? values.operator
              : null,
          durationSeconds: values.duration != old.duration
              ? _seconds(values)
              : null,
          severity: values.severity != old.severity ? values.severity : null,
        ),
      );
    } else {
      saved = await alerts.createRule(
        values.serverId,
        NewAlertRule(
          kind: values.kind,
          serviceId: values.serviceId,
          operator: isMetric ? values.operator : null,
          threshold: isMetric ? parseNumber(values.threshold) : null,
          durationSeconds: _seconds(values)!,
          severity: values.severity,
        ),
      );
    }
    if (!ref.mounted) return;
    ref.read(rulesProvider(values.serverId).notifier).put(saved);
    reloadAlertSummaries(ref);
  }

  /// The sheet would cover a snackbar. It closes only when nothing can be changed.
  @override
  Map<String, String> fieldErrors(ApiException error) {
    final known = super.fieldErrors(error);
    return switch (error.code) {
      _ when known.isNotEmpty => known,
      ApiErrorCode.forbidden || ApiErrorCode.notFound => const {},
      _ => {RuleFields.form: error.message},
    };
  }
}

/// Deletes the given rule.
final deleteRuleProvider = NotifierProvider.autoDispose
    .family<RuleDeleter, FormStatus, AlertRule>(RuleDeleter.new);

class RuleDeleter extends FormNotifier<void> {
  RuleDeleter(this._rule);

  final AlertRule _rule;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(void values) async {
    await ref.read(repositoriesProvider).alerts.deleteRule(_rule.id);
    if (!ref.mounted) return;
    ref.read(rulesProvider(_rule.serverId).notifier).drop(_rule.id);
    // It resolves the active alerts of the rule.
    reloadAlertSummaries(ref);
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}
}
