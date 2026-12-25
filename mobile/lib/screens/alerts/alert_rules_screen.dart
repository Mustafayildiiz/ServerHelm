import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/alert_providers.dart';
import '../../providers/server_providers.dart';
import '../../providers/service_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'rule_sheet.dart';

/// 10. The rules of every server on which the user has `alert.manage`.
class AlertRulesScreen extends ConsumerStatefulWidget {
  const AlertRulesScreen({super.key});

  @override
  ConsumerState<AlertRulesScreen> createState() => _AlertRulesScreenState();
}

class _AlertRulesScreenState extends ConsumerState<AlertRulesScreen>
    with RuleSheets {
  @override
  void reloadRules() {
    ref
      ..invalidate(rulesProvider)
      ..invalidate(serversProvider);
  }

  Future<void> _refresh() {
    // An error of one server stays in its section.
    ref.invalidate(rulesProvider);
    return ref.refresh(serversProvider(allServers).future);
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(serversProvider(allServers));
    final servers = [
      if (DataView.shows(value))
        for (final server in value.requireValue)
          if (server.can(Capability.alertManage)) server,
    ];
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleAlertRules,
        onBack: () => goBack(context, fallback: AppRoutes.alerts),
      ),
      action: servers.isEmpty
          ? null
          : (label: Strings.addRule, onPressed: (_) => addRule(servers)),
      builder: (context, padding) => AutoRefresh(
        edgeOffset: padding.top,
        onRefresh: _refresh,
        child: DataView(
          value: value,
          errorTitle: Strings.rulesFailed,
          onRetry: reloadRules,
          list: null,
          frame: (state) => AppPageColumns(padding: padding, leading: [state]),
          builder: (context, _) => AppPageColumns(
            padding: padding,
            leading: [
              // The row that leads here is hidden then, but a link still works.
              if (servers.isEmpty)
                FeedbackState.error(
                  title: Strings.rulesFailed,
                  message: Strings.errorForbidden,
                  onRetry: reloadRules,
                )
              else
                _RuleSections(
                  servers: servers,
                  onEdit: editRule,
                  onReload: reloadRules,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RuleSections extends ConsumerWidget {
  const _RuleSections({
    required this.servers,
    required this.onEdit,
    required this.onReload,
  });

  final List<Server> servers;
  final ValueChanged<AlertRule> onEdit;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasNoRules = servers.every(
      (server) => ref.watch(
        rulesProvider(server.id).select(
          (rules) => DataView.shows(rules) && rules.requireValue.isEmpty,
        ),
      ),
    );
    if (hasNoRules) {
      return const FeedbackState.empty(
        icon: AppIcons.funnel,
        title: Strings.noRules,
        message: Strings.noRulesText,
      );
    }
    final gap = AppPage.hasHeaderRow(context) ? AppSpacing.s12 : AppSpacing.s16;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        for (final server in servers) ...[
          SectionHeader(server.name),
          _ServerRules(
            key: ValueKey(server.id),
            serverId: server.id,
            onEdit: onEdit,
            onReload: onReload,
            // Once, below the last rule.
            note: server == servers.last
                ? const PageNote(Strings.rulesNote)
                : null,
          ),
        ],
      ],
    );
  }
}

/// The rules of one server in two groups: below each other in portrait, side by side in
/// landscape.
class _ServerRules extends ConsumerWidget {
  const _ServerRules({
    super.key,
    required this.serverId,
    required this.onEdit,
    required this.onReload,
    required this.note,
  });

  final String serverId;
  final ValueChanged<AlertRule> onEdit;
  final VoidCallback onReload;
  final Widget? note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final landscape = AppPage.hasHeaderRow(context);
    final gap = landscape ? AppSpacing.s12 : AppSpacing.s16;
    return DataView(
      value: ref.watch(rulesProvider(serverId)),
      errorTitle: Strings.rulesFailed,
      onRetry: () => ref.invalidate(rulesProvider(serverId)),
      list: null,
      builder: (context, rules) {
        final half = (rules.length / 2).ceil();
        final first = rules.isEmpty
            ? const PageNote(Strings.noRules)
            : _group(rules.sublist(0, half));
        final second = [
          if (rules.length > half) _group(rules.sublist(half)),
          ?note,
        ];
        if (second.isEmpty && !landscape) return first;
        final rest = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: second,
        );
        return landscape
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.s16,
                children: [
                  Expanded(child: first),
                  Expanded(child: rest),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [first, rest],
              );
      },
    );
  }

  Widget _group(List<AlertRule> rules) => ListGroup(
    children: [
      for (final rule in rules)
        _RuleRow(
          key: ValueKey(rule.id),
          rule: rule,
          onTap: () => onEdit(rule),
          onReload: onReload,
        ),
    ],
  );
}

class _RuleRow extends ConsumerWidget {
  const _RuleRow({
    super.key,
    required this.rule,
    required this.onTap,
    required this.onReload,
  });

  final AlertRule rule;
  final VoidCallback onTap;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = toggleRuleProvider(rule.id);
    final busy = ref.watch(provider.select((form) => form.busy));
    final isOn = busy ? ref.read(provider.notifier).wanted : rule.enabled;
    final serviceName = switch (rule.serviceId) {
      null => null,
      final id => ref.watch(
        servicesProvider((serverId: rule.serverId, query: allServices)).select(
          (services) =>
              services.value?.where((it) => it.id == id).firstOrNull?.name,
        ),
      ),
    };
    return PermissionRow(
      label: ruleSummary(rule, serviceName: serviceName),
      stateText: isOn ? Strings.ruleOn : Strings.ruleOff,
      value: isOn,
      // A second tap while the first one is on its way does nothing.
      onChanged: (enabled) => showChangeResult(
        context,
        ref.read(provider.notifier).submit(enabled),
        reload: onReload,
      ),
      onTap: onTap,
    );
  }
}
