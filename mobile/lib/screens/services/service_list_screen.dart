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
    // For the cards, see `ServiceCard`.
    ref.watch(serverProvider(widget.serverId));
    final all = ref.watch(_services(allServices)).value ?? const [];
    final services = _services(_query);

    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleServices,
        onBack: () =>
            goBack(context, fallback: AppRoutes.server(widget.serverId)),
      ),
      builder: (context, padding) {
        Widget page(List<Widget> cards) => AppPageColumns(
          padding: padding,
          leading: [
            AppSearchBar(
              hint: Strings.searchServices,
              controller: _search,
              onChanged: (_) => _typed(),
              onSubmitted: (_) => _startSearch(),
              onFilter: _openFilter,
              filterActive: _filter != _noFilter,
            ),
            if (all.isNotEmpty) _chips(),
            ...cards.take(1),
          ],
          trailing: cards.skip(1).toList(),
        );

        return AutoRefresh(
          every: AutoRefresh.usual,
          edgeOffset: padding.top,
          onRefresh: _refresh,
          child: DataView(
            value: ref.watch(services),
            errorTitle: Strings.servicesFailed,
            onRetry: () => ref.invalidate(services),
            loadingCards: 3,
            frame: (state) => page([state]),
            builder: (context, services) => page(_cards(services)),
          ),
        );
      },
    );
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

  List<Widget> _cards(List<Service> services) {
    final shown = [
      for (final service in services)
        if ((_filter.status == null || service.status == _filter.status) &&
            (_filter.kind == null || service.kind == _filter.kind))
          service,
    ];
    if (shown.isNotEmpty) {
      return [
        for (final service in shown)
          ServiceCard(
            key: ValueKey(service.id),
            service: service,
            onReload: _refresh,
            onTap: () => context.push(AppRoutes.service(service.id)),
            onLog: () => context.push(
              AppRoutes.service(service.id),
              extra: ServiceDetailRequest.fetchLog,
            ),
          ),
      ];
    }
    return [
      if (services.isEmpty && _query == allServices)
        const FeedbackState.empty(
          icon: AppIcons.hardDrives,
          title: Strings.noServices,
          message: Strings.noServicesText,
        )
      else
        const FeedbackState.empty(
          icon: AppIcons.search,
          title: Strings.noResults,
          message: Strings.noResultsText,
        ),
    ];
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
