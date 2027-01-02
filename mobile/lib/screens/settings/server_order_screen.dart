import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/customization.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/customization_provider.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import 'server_look_sheet.dart';

/// 34. The order of the servers on the screens 3 and 4, and the icon of each.
class ServerOrderScreen extends ConsumerWidget {
  const ServerOrderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = serversProvider(allServers);
    return AppPage(
      showsTabBar: false,
      topBar: GlassTopBar.detail(
        title: Strings.titleServerOrder,
        onBack: () => goBack(context, fallback: AppRoutes.settings),
      ),
      builder: (context, padding) {
        Widget page(Widget state) =>
            AppPageColumns(padding: padding, leading: [state]);
        return DataView(
          value: ref.watch(provider),
          list: null,
          errorTitle: Strings.serversFailed,
          onRetry: () => ref.invalidate(provider),
          frame: page,
          builder: (context, servers) => servers.isEmpty
              ? page(
                  const FeedbackState.empty(
                    icon: AppIcons.hardDrives,
                    title: Strings.noServers,
                    message: Strings.noServersText,
                  ),
                )
              : Consumer(
                  builder: (context, ref, _) =>
                      _list(context, ref, padding, servers),
                ),
        );
      },
    );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    EdgeInsets padding,
    List<Server> all,
  ) {
    final custom = ref.watch(customizationProvider);
    final notifier = ref.read(customizationProvider.notifier);
    final servers = custom.ordered(all, (server) => server.id);
    final ids = [for (final server in servers) server.id];
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: padding.copyWith(bottom: AppSpacing.s16),
          sliver: const SliverToBoxAdapter(
            child: PageNote(Strings.serverOrderNote),
          ),
        ),
        SliverPadding(
          padding: padding.copyWith(top: 0, bottom: 0),
          sliver: SliverReorderGroup(
            onMoved: (from, to) =>
                notifier.setServerOrder(moved(ids, from, to)),
            children: [
              for (final server in servers)
                _ServerRow(
                  key: ValueKey(server.id),
                  name: server.name,
                  look: custom.looks[server.id],
                  onTap: () => editServerLook(context, ref, server),
                ),
            ],
          ),
        ),
        SliverPadding(
          padding: padding.copyWith(top: 0),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: AppLink(
                label: Strings.sortByName,
                onPressed: () => notifier.setServerOrder(
                  idsByName(
                    servers,
                    idOf: (server) => server.id,
                    nameOf: (server) => server.name,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ServerRow extends StatelessWidget {
  const _ServerRow({
    super.key,
    required this.name,
    required this.look,
    required this.onTap,
  });

  final String name;
  final ServerLook? look;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TappableSurface(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        0,
        AppSpacing.s8,
        AppSpacing.s16,
        AppSpacing.s8,
      ),
      child: Row(
        spacing: AppSpacing.s12,
        children: [
          switch (look) {
            final look? => ServerMark(look),
            null => const LeadingCircle.icon(AppIcons.hardDrives),
          },
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AppText.body),
                PageNote(switch (look) {
                  final look? => Strings.serverLook(
                    look.icon.label,
                    AccentRow.nameOf(look.tint),
                  ),
                  null => Strings.noIcon,
                }),
              ],
            ),
          ),
          const RowCaret(),
        ],
      ),
    ),
  );
}
