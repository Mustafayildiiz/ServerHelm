import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/server_providers.dart';
import '../../providers/service_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'service_card.dart';
import 'service_commands.dart';
import 'service_detail_screen.dart';

/// `null` stands for all.
typedef _Filter = ({ServiceStatus? status, ServiceKind? kind});

/// 8. The services of a server, with search and filters.
class ServiceListScreen extends ConsumerStatefulWidget {
  const ServiceListScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServiceListScreen> createState() => _ServiceListScreenState();
}

class _ServiceListScreenState extends ConsumerState<ServiceListScreen> {
  /// Time without typing before a search starts, as on screen 4.
  static const _searchDelay = Duration(milliseconds: 300);
  static const _Filter _noFilter = (status: null, kind: null);

  final _search = TextEditingController();

  /// The field moves between the content and the header row when the phone is turned.
  final _searchKey = GlobalKey();
  Timer? _typing;

  /// What the list was loaded with. [_search] is ahead of it while the user types.
  String _query = allServices;
  _Filter _filter = _noFilter;

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  FutureProvider<List<Service>> _services(String query) =>
      servicesProvider((serverId: widget.serverId, query: query));

  void _typed() {
    _typing?.cancel();
    _typing = Timer(_searchDelay, _startSearch);
  }

  void _startSearch() {
    _typing?.cancel();
    setState(() => _query = _search.text.trim());
  }

  Future<void> _refresh() => Future.wait([
    for (final query in {_query, allServices})
      ref.refresh(_services(query).future),
    ref.refresh(serverProvider(widget.serverId).future),
  ]);

  Future<void> _openFilter() async {
    final chosen = ValueNotifier(_filter);
    final filter = await showGlassSheet<_Filter>(
      context,
      title: Strings.filter,
      content: (_) => _FilterFields(chosen),
      actions: (sheet) => [
        AppButton(
          label: Strings.apply,
          onPressed: () => Navigator.of(sheet).pop(chosen.value),
        ),
        AppButton.secondary(
          label: Strings.clear,
          onPressed: () => Navigator.of(sheet).pop(_noFilter),
        ),
      ],
    );
    if (filter != null && mounted) setState(() => _filter = filter);
  }

  @override
  Widget build(BuildContext context) {
    // For the cards, see `ServiceCard`. Nothing here shows it.
    ref.listen(serverProvider(widget.serverId), (_, _) {});
    final search = AppSearchBar(
      key: _searchKey,
      hint: Strings.searchServices,
      controller: _search,
      onChanged: (_) => _typed(),
      onSubmitted: (_) => _startSearch(),
      onFilter: _openFilter,
      filterActive: _filter != _noFilter,
    );
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleServices,
        onBack: () =>
            goBack(context, fallback: AppRoutes.server(widget.serverId)),
      ),
      tool: search,
      startsWithFilters: true,
      builder: (context, padding) => AutoRefresh(
        every: AutoRefresh.usual,
        edgeOffset: padding.top,
        onRefresh: _refresh,
        child: Consumer(
          builder: (context, ref, _) {
            final all = ref.watch(_services(allServices)).value ?? const [];
            final header = [
              if (!AppPage.hasHeaderRow(context)) search,
              if (all.isNotEmpty) _chips(),
            ];
            Widget page(Widget state) => AppPageList(
              padding: padding,
              header: [...header, state],
              itemCount: 0,
              itemBuilder: (_, _) => const SizedBox.shrink(),
            );
            return DataView(
              value: ref.watch(_services(_query)),
              errorTitle: Strings.servicesFailed,
              onRetry: () => ref.invalidate(_services(_query)),
              loadingCards: 3,
              frame: page,
              builder: (context, services) {
                final shown = [
                  for (final service in services)
                    if ((_filter.status == null ||
                            service.status == _filter.status) &&
                        (_filter.kind == null || service.kind == _filter.kind))
                      service,
                ];
                if (shown.isEmpty) {
                  return page(
                    services.isEmpty && _query == allServices
                        ? _noServices
                        : _noResults,
                  );
                }
                final entries = _entries(shown);
                return AppPageList(
                  padding: padding,
                  header: header,
                  itemCount: entries.length,
                  // A header must not share a line with a card.
                  fullWidth: entries.length != shown.length,
                  itemBuilder: (context, index) => switch (entries[index]) {
                    final _Group group => _GroupHeader(
                      key: ValueKey('group:${group.name}'),
                      serverId: widget.serverId,
                      group: group,
                      onDone: _refresh,
                    ),
                    final Service service => _card(service),
                    _ => const SizedBox.shrink(),
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  /// The cards, under a [_Group] header per Compose project. A list without any group
  /// stays flat.
  static List<Object> _entries(List<Service> services) {
    if (services.every((service) => service.groupName == null)) return services;
    final groups = <String?, List<Service>>{};
    for (final service in services) {
      (groups[service.groupName] ??= []).add(service);
    }
    final names = groups.keys.nonNulls.toList()..sort();
    return [
      for (final name in [...names, if (groups.containsKey(null)) null]) ...[
        _Group(name, groups[name]!),
        ...groups[name]!,
      ],
    ];
  }

  Widget _chips() => FilterChipWrap(
    children: [
      for (final status in const [
        null,
        ServiceStatus.running,
        ServiceStatus.stopped,
      ])
        AppFilterChip(
          label: status == null ? Strings.all : serviceStatusLabel(status),
          selected: _filter.status == status,
          onTap: () =>
              setState(() => _filter = (status: status, kind: _filter.kind)),
        ),
    ],
  );

  Widget _card(Service service) => ServiceCard(
    key: ValueKey(service.id),
    service: service,
    onReload: _refresh,
    onTap: () => context.push(AppRoutes.service(service.id)),
    onLog: () => context.push(
      AppRoutes.service(service.id),
      extra: ServiceDetailRequest.fetchLog,
    ),
  );

  static const _noServices = FeedbackState.empty(
    icon: AppIcons.hardDrives,
    title: Strings.noServices,
    message: Strings.noServicesText,
  );

  static const _noResults = FeedbackState.empty(
    icon: AppIcons.search,
    title: Strings.noResults,
    message: Strings.noResultsText,
  );
}

class _Group {
  const _Group(this.name, this.services);

  /// `null` for the services without a group.
  final String? name;
  final List<Service> services;
}

/// Name and state of a group, with the button that starts its stopped services.
class _GroupHeader extends ConsumerWidget {
  const _GroupHeader({
    super.key,
    required this.serverId,
    required this.group,
    required this.onDone,
  });

  final String serverId;
  final _Group group;
  final Future<void> Function() onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = group.name;
    final present = [
      for (final service in group.services)
        if (service.status != ServiceStatus.missing) service,
    ];
    final running = present
        .where(
          (service) =>
              service.status == ServiceStatus.running ||
              service.status == ServiceStatus.unhealthy,
        )
        .length;
    final title = SectionHeader(
      '${name ?? Strings.otherGroup} · '
      '${Strings.groupRunning(running, present.length)}',
    );
    if (name == null) return title;

    final provider = groupStartProvider((serverId: serverId, group: name));
    final progress = ref.watch(provider);
    final online =
        ref.watch(serverProvider(serverId)).value?.health !=
        ServerHealth.offline;
    final startable = [
      for (final service in present)
        if (service.activeCommand == null &&
            service.possibleActions.contains(CommandAction.start))
          service,
    ];
    if (progress == null && (!online || startable.isEmpty)) return title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s8,
      children: [
        title,
        AppButton.secondary(
          label: progress == null
              ? Strings.startAll
              : Strings.groupStarting(progress.index, progress.total),
          onPressed: progress != null
              ? null
              : () async {
                  final total = startable.length;
                  final started = await ref
                      .read(provider.notifier)
                      .start(startable);
                  if (started == null || !context.mounted) return;
                  showGlassSnackbar(
                    context,
                    Strings.groupStarted(name, started, total),
                    kind: started == total
                        ? SnackbarKind.success
                        : SnackbarKind.error,
                  );
                  // The agent reports the new state a moment after the result.
                  await Future<void>.delayed(serviceStatusDelay);
                  if (context.mounted) await onDone();
                },
        ),
      ],
    );
  }
}

/// Content of the filter sheet. The choice counts only with "Uygula".
class _FilterFields extends StatelessWidget {
  const _FilterFields(this.chosen);

  final ValueNotifier<_Filter> chosen;

  static const _statuses = [
    null,
    ServiceStatus.running,
    ServiceStatus.stopped,
    ServiceStatus.restarting,
    ServiceStatus.unhealthy,
    ServiceStatus.missing,
  ];
  static const _kinds = [null, ServiceKind.container, ServiceKind.gameServer];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: chosen,
    builder: (_, filter, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s16,
      children: [
        const SectionHeader(Strings.filterStatus),
        FilterChipWrap(
          children: [
            for (final status in _statuses)
              AppFilterChip(
                label: status == null
                    ? Strings.all
                    : serviceStatusLabel(status),
                selected: filter.status == status,
                onTap: () => chosen.value = (status: status, kind: filter.kind),
              ),
          ],
        ),
        const SectionHeader(Strings.filterKind),
        FilterChipWrap(
          children: [
            for (final kind in _kinds)
              AppFilterChip(
                label: kind == null ? Strings.all : serviceKindLabel(kind),
                selected: filter.kind == kind,
                onTap: () => chosen.value = (status: filter.status, kind: kind),
              ),
          ],
        ),
      ],
    ),
  );
}
