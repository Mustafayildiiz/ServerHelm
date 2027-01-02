import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/customization.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../models/models.dart';
import '../../providers/customization_provider.dart';
import '../../providers/server_providers.dart';
import '../../providers/service_providers.dart';
import '../../widgets/widgets.dart';
import '../services/service_list_screen.dart';
import '../services/service_toggle_row.dart';

/// 33. The services of a server that are always on screen 3, and their order.
class PinnedServicesScreen extends ConsumerWidget {
  const PinnedServicesScreen({super.key, required this.serverId});

  final String serverId;

  static const double _minColumn = 240;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(
      serversProvider(allServers).select(
        (servers) => servers.value
            ?.where((server) => server.id == serverId)
            .firstOrNull
            ?.name,
      ),
    );
    final provider = servicesProvider((serverId: serverId, query: allServices));
    return AppPage(
      showsTabBar: false,
      topBar: GlassTopBar.detail(
        title: Strings.pinnedServices,
        subtitle: name,
        onBack: () => goBack(context, fallback: AppRoutes.homeSettings),
      ),
      builder: (context, padding) {
        Widget page(Widget state) =>
            AppPageColumns(padding: padding, leading: [state]);
        return DataView(
          value: ref.watch(provider),
          list: null,
          errorTitle: Strings.servicesFailed,
          onRetry: () => ref.invalidate(provider),
          frame: page,
          builder: (context, all) {
            final services = [
              for (final service in all)
                if (service.status != ServiceStatus.missing) service,
            ];
            return services.isEmpty
                ? page(ServiceListScreen.noServicesState)
                : _choice(ref, padding, services);
          },
        );
      },
    );
  }

  Widget _choice(WidgetRef ref, EdgeInsets padding, List<Service> services) {
    final pins = ref.watch(
      customizationProvider.select((custom) => custom.pins[serverId]),
    );
    final byId = {for (final service in services) service.id: service};
    final pinned = [for (final id in pins ?? const <String>[]) ?byId[id]];
    final ids = [for (final service in pinned) service.id];
    final others = [
      for (final service in services)
        if (!ids.contains(service.id)) service,
    ];
    final isFull = pinned.length >= Customization.mostPins;
    void save(List<String> ids) =>
        ref.read(customizationProvider.notifier).setPins(serverId, ids);
    return AppPageColumns(
      padding: padding,
      minColumn: _minColumn,
      leading: [
        SectionHeader(
          Strings.pinned,
          detail: Strings.pinnedOf(pinned.length, Customization.mostPins),
        ),
        if (pinned.isEmpty)
          const PageNote(Strings.nothingPinned)
        else
          ReorderGroup(
            onMoved: (from, to) => save(moved(ids, from, to)),
            children: [
              for (final service in pinned)
                ServiceToggleRow(
                  service,
                  key: ValueKey(service.id),
                  isChosen: true,
                  start: 0,
                  onChanged: (_) => save([
                    for (final id in ids)
                      if (id != service.id) id,
                  ]),
                ),
            ],
          ),
        const PageNote(Strings.pinnedNote),
      ],
      trailing: [
        if (others.isNotEmpty) ...[
          const SectionHeader(Strings.otherServices),
          if (isFull) const PageNote(Strings.mostServicesReached),
          ListGroup(
            children: [
              for (final service in others)
                ServiceToggleRow(
                  service,
                  key: ValueKey(service.id),
                  isChosen: false,
                  isLocked: isFull,
                  onChanged: (_) => save([...ids, service.id]),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
