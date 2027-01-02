import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/customization.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/customization_provider.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';

/// 32. How screen 3 looks: its cards, its sections and the services that are always there.
class HomeSettingsScreen extends ConsumerWidget {
  const HomeSettingsScreen({super.key});

  /// A label still fits next to its handle and switch.
  static const double _minColumn = 240;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = ref.watch(customizationProvider);
    final notifier = ref.read(customizationProvider.notifier);
    return AppPage(
      showsTabBar: false,
      topBar: GlassTopBar.detail(
        title: Strings.titleHomeSettings,
        onBack: () => goBack(context, fallback: AppRoutes.settings),
      ),
      builder: (context, padding) => AppPageColumns(
        padding: padding,
        minColumn: _minColumn,
        leading: [
          const SectionHeader(Strings.serverCard),
          ServerCard.overview(
            name: Strings.sampleServer,
            subtitle: Strings.sampleUptime,
            status: const StatusBadge(
              kind: StatusKind.success,
              label: Strings.healthOk,
            ),
            look: custom.cardLook,
            meters: const [
              (Strings.cpu, 12),
              (Strings.ram, 31),
              (Strings.disk, 6),
            ],
            details: const [(Strings.temperature, Strings.sampleTemperature)],
          ),
          Segment(
            options: {for (final look in CardLook.values) look: look.label},
            selected: custom.cardLook,
            onChanged: notifier.setCardLook,
          ),
        ],
        trailing: [
          const SectionHeader(Strings.sections),
          ReorderGroup(
            onMoved: notifier.moveSection,
            children: [
              for (final section in custom.sections)
                ToggleRow(
                  key: ValueKey(section),
                  label: section.label,
                  value: !custom.hidden.contains(section),
                  start: 0,
                  onChanged: (isShown) =>
                      notifier.showSection(section, isShown: isShown),
                ),
            ],
          ),
          const PageNote(Strings.sectionsNote),
          ..._pins(context, ref, custom),
        ],
      ),
    );
  }

  List<Widget> _pins(
    BuildContext context,
    WidgetRef ref,
    Customization custom,
  ) {
    final provider = serversProvider(allServers);
    final value = ref.watch(provider);
    final servers = custom.ordered([
      for (final server in value.value ?? const <Server>[])
        if (server.health != ServerHealth.pending &&
            server.can(Capability.serviceView))
          server,
    ], (server) => server.id);
    if (value.hasValue && servers.isEmpty) return const [];
    return [
      const SectionHeader(Strings.pinnedServices),
      DataView(
        value: value,
        list: null,
        errorTitle: Strings.serversFailed,
        onRetry: () => ref.invalidate(provider),
        builder: (context, _) => ListGroup(
          children: [
            for (final server in servers)
              SettingRow(
                label: server.name,
                value: switch (custom.pins[server.id]) {
                  final pins? => Strings.serviceCount(pins.length),
                  null => Strings.automatic,
                },
                onTap: () => context.push(AppRoutes.pinnedServices(server.id)),
              ),
          ],
        ),
      ),
    ];
  }
}
