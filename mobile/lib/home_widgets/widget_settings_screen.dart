import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../models/models.dart';
import '../providers/app_providers.dart';
import '../providers/server_providers.dart';
import '../providers/service_providers.dart';
import '../screens/labels.dart';
import '../widgets/widgets.dart';
import 'home_widget_provider.dart';
import 'home_widgets.dart';

/// Chooses the server, and the services, that a widget shows. Android opens it when the
/// widget is added, and later with a long press on it (docs/17, Ana ekran widget'ları).
class WidgetSettingsScreen extends ConsumerStatefulWidget {
  const WidgetSettingsScreen({super.key, required this.widget});

  /// As it is now. Without a server it is being added.
  final HomeWidget widget;

  @override
  ConsumerState<WidgetSettingsScreen> createState() =>
      _WidgetSettingsScreenState();
}

class _WidgetSettingsScreenState extends ConsumerState<WidgetSettingsScreen> {
  static const _most = 4;
  static final _servers = serversProvider(allServers);

  /// A name still fits next to its switch.
  static const double _minColumn = 240;

  late String? _serverId = widget.widget.serverId;

  /// `null` until the user changes it: then it follows from the services that there are.
  late Set<String>? _chosen = _serverId == null
      ? null
      : {for (final service in widget.widget.services) service.id};
  bool _isSaving = false;

  HomeWidgets get _widgets => ref.read(homeWidgetsProvider);
  bool get _hasServices => widget.widget.kind == HomeWidgetKind.services;

  void _chooseServer(String id) {
    if (id == _serverId) return;
    setState(() {
      _serverId = id;
      _chosen = null;
    });
  }

  Set<String> _chosenOf(List<Service> services) => switch (_chosen) {
    final chosen? => {
      for (final service in services)
        if (chosen.contains(service.id)) service.id,
    },
    null when services.length <= _most => {
      for (final service in services) service.id,
    },
    null => const {},
  };

  Future<void> _save(String serverId, List<ChosenService> services) async {
    setState(() => _isSaving = true);
    await _widgets.choose(serverId, services);
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final isSignedIn = ref.watch(currentUserProvider) != null;
    final servers = isSignedIn ? ref.watch(_servers) : null;
    final hasServers =
        servers != null &&
        DataView.shows(servers) &&
        servers.requireValue.isNotEmpty;
    // The only server needs no choice.
    final list = hasServers ? servers.requireValue : const <Server>[];
    final server = switch (_serverId) {
      null => list.length == 1 ? list.single : null,
      final id => list.where((server) => server.id == id).firstOrNull,
    };
    final services = server == null || !_hasServices
        ? null
        : ref.watch(
            servicesProvider((serverId: server.id, query: allServices)),
          );
    final loaded = services != null && DataView.shows(services)
        ? services.requireValue
              .where((service) => service.status != ServiceStatus.missing)
              .toList()
        : const <Service>[];
    final chosen = _chosenOf(loaded);
    final onSave =
        server == null || _isSaving || (_hasServices && chosen.isEmpty)
        ? null
        : () => _save(server.id, [
            for (final service in loaded)
              if (chosen.contains(service.id))
                (id: service.id, name: service.name),
          ]);
    final label = widget.widget.serverId == null ? Strings.add : Strings.save;
    return AppPage(
      showsTabBar: false,
      topBar: GlassTopBar.detail(
        title: _hasServices
            ? Strings.titleServicesWidget
            : Strings.titleServerWidget,
        onBack: () => unawaited(_widgets.cancel()),
      ),
      tool: hasServers
          ? HeaderButton(label: label, busy: _isSaving, onPressed: onSave)
          : null,
      showsSaveBar: hasServers,
      saveBar: SaveBar.submit(label: label, busy: _isSaving, onSubmit: onSave),
      builder: (context, padding) {
        Widget page(Widget state) =>
            AppPageColumns(padding: padding, leading: [state]);
        if (servers == null) {
          return page(
            FeedbackState.empty(
              icon: AppIcons.user,
              title: Strings.widgetSignIn,
              message: Strings.widgetSignInText,
              actionLabel: Strings.openApp,
              onAction: () => unawaited(_widgets.openApp()),
            ),
          );
        }
        return DataView(
          value: servers,
          list: null,
          errorTitle: Strings.serversFailed,
          onRetry: () => ref.invalidate(_servers),
          frame: page,
          builder: (context, servers) => servers.isEmpty
              ? page(
                  FeedbackState.empty(
                    icon: AppIcons.hardDrives,
                    title: Strings.noServers,
                    message: Strings.widgetNoServersText,
                    actionLabel: Strings.openApp,
                    onAction: () => unawaited(_widgets.openApp()),
                  ),
                )
              : AppPageColumns(
                  padding: padding,
                  minColumn: _minColumn,
                  leading: [
                    const SectionHeader(Strings.titleServer),
                    ListGroup(
                      children: [
                        for (final item in servers)
                          _ServerRow(
                            item,
                            isSelected: item.id == server?.id,
                            onTap: () => _chooseServer(item.id),
                          ),
                      ],
                    ),
                    if (!_hasServices) const PageNote(Strings.serverWidgetNote),
                  ],
                  trailing: services == null
                      ? const []
                      : _servicesOf(server!.id, services, loaded, chosen),
                ),
        );
      },
    );
  }

  List<Widget> _servicesOf(
    String serverId,
    AsyncValue<List<Service>> value,
    List<Service> services,
    Set<String> chosen,
  ) {
    final isFull = chosen.length >= _most;
    return [
      SectionHeader(
        Strings.titleServices,
        detail: services.isEmpty
            ? null
            : Strings.chosenOf(chosen.length, _most),
      ),
      if (services.length > _most)
        PageNote(
          isFull ? Strings.mostServicesReached : Strings.mostServices(_most),
        ),
      DataView(
        value: value,
        list: null,
        errorTitle: Strings.servicesFailed,
        onRetry: () => ref.invalidate(
          servicesProvider((serverId: serverId, query: allServices)),
        ),
        builder: (context, _) => services.isEmpty
            ? const FeedbackState.empty(
                icon: AppIcons.hardDrives,
                title: Strings.noServices,
                message: Strings.noServicesText,
              )
            : ListGroup(
                children: [
                  for (final service in services)
                    _ServiceRow(
                      service,
                      isChosen: chosen.contains(service.id),
                      isLocked: isFull && !chosen.contains(service.id),
                      onChanged: (value) => setState(() {
                        _chosen = {
                          for (final id in chosen)
                            if (id != service.id) id,
                          if (value) service.id,
                        };
                      }),
                    ),
                ],
              ),
      ),
    ];
  }
}

class _ServerRow extends StatelessWidget {
  const _ServerRow(
    this.server, {
    required this.isSelected,
    required this.onTap,
  });

  final Server server;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = healthBadge(server.health);
    return Semantics(
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      child: TappableSurface(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s8,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.touch),
            child: Row(
              spacing: AppSpacing.s12,
              children: [
                // The text says it.
                ExcludeSemantics(child: StatusIcon(badge)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(server.name, style: AppText.bodyStrong),
                      PageNote(badge.label),
                    ],
                  ),
                ),
                if (isSelected)
                  Icon(AppIcons.check, color: context.colors.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow(
    this.service, {
    required this.isChosen,
    required this.isLocked,
    required this.onChanged,
  });

  /// The colour of a switch does not change when it is disabled.
  static const _lockedOpacity = 0.45;

  final Service service;
  final bool isChosen;
  final bool isLocked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: isLocked ? _lockedOpacity : 1,
    child: ToggleRow(
      label: service.name,
      description: serviceStatusLabel(service.status),
      value: isChosen,
      onChanged: isLocked ? null : onChanged,
    ),
  );
}
