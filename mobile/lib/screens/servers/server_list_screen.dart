import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/customization_provider.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../root_top_bar.dart';
import 'server_management.dart';
import 'server_summary_card.dart';

/// Asks for the search field with the keyboard. The list stays alive behind the other
/// destinations, so every request has to be a new object: asking twice works too.
class SearchRequest {}

/// 4. All servers of the user, with search and filters.
class ServerListScreen extends ConsumerStatefulWidget {
  const ServerListScreen({super.key, this.request});

  final SearchRequest? request;

  @override
  ConsumerState<ServerListScreen> createState() => _ServerListScreenState();
}

class _ServerListScreenState extends ConsumerState<ServerListScreen>
    with ServerManagement<ServerListScreen> {
  /// Time without typing before a search starts (docs/17, 4).
  static const _searchDelay = Duration(milliseconds: 300);

  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// The field moves between the content and the header row when the phone is turned.
  final _searchKey = GlobalKey();
  Timer? _typing;

  /// What the list was loaded with. [_search] is ahead of it while the user types.
  String _query = allServers;
  ServerHealth? _health;

  @override
  void initState() {
    super.initState();
    if (widget.request != null) _focusSearch();
    // The home screen has loaded the servers before. Show them and load them again.
    if (ref.read(serversProvider(allServers)).hasValue) {
      scheduleMicrotask(() {
        if (mounted) _refresh().ignore();
      });
    }
  }

  @override
  void didUpdateWidget(ServerListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final request = widget.request;
    if (request != null && request != oldWidget.request) _focusSearch();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() {
    // In this frame the page may still be behind another destination.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_searchFocus.hasFocus) {
        // The user closed the keyboard, which leaves the focus where it is.
        SystemChannels.textInput.invokeMethod<void>('TextInput.show').ignore();
      }
      _searchFocus.requestFocus();
    });
  }

  void _typed() {
    _typing?.cancel();
    _typing = Timer(_searchDelay, _startSearch);
  }

  void _startSearch() {
    _typing?.cancel();
    setState(() => _query = _search.text.trim());
  }

  Future<void> _refresh() {
    ref.invalidate(unreadCountProvider);
    return Future.wait([
      for (final query in {_query, allServers})
        ref.refresh(serversProvider(query).future),
    ]);
  }

  Future<void> _openMenu(BuildContext anchor) async {
    final route = await showGlassContextMenu<String>(
      anchor,
      items: const [
        GlassMenuItem(
          value: AppRoutes.addServer,
          icon: AppIcons.hardDrives,
          label: Strings.titleAddServer,
        ),
        GlassMenuItem(
          value: AppRoutes.acceptInvite,
          icon: AppIcons.userPlus,
          label: Strings.joinWithCode,
        ),
      ],
    );
    if (route != null && mounted) unawaited(context.push(route));
  }

  @override
  Widget build(BuildContext context) {
    final search = AppSearchBar(
      key: _searchKey,
      hint: Strings.searchServers,
      controller: _search,
      focusNode: _searchFocus,
      onChanged: (_) => _typed(),
      onSubmitted: (_) => _startSearch(),
    );
    return AppPage(
      topBar: rootTopBar(context, ref, title: Strings.navServers),
      tool: search,
      action: (label: Strings.titleAddServer, onPressed: _openMenu),
      startsWithFilters: true,
      builder: (context, padding) => AutoRefresh(
        every: AutoRefresh.usual,
        edgeOffset: padding.top,
        onRefresh: _refresh,
        child: Consumer(
          builder: (context, ref, _) {
            // The filters depend on every server, not only on the ones that were found.
            final custom = ref.watch(customizationProvider);
            final all =
                ref.watch(serversProvider(allServers)).value ?? const [];
            final header = [
              if (!AppPage.hasHeaderRow(context)) search,
              if (all.isNotEmpty) _filters(all),
            ];
            Widget page(Widget state) => AppPageList(
              padding: padding,
              header: [...header, state],
              itemCount: 0,
              itemBuilder: (_, _) => const SizedBox.shrink(),
            );
            return DataView(
              value: ref.watch(serversProvider(_query)),
              errorTitle: Strings.serversFailed,
              onRetry: () => ref.invalidate(serversProvider(_query)),
              loadingCards: 3,
              frame: page,
              builder: (context, found) {
                final servers = custom.ordered(found, (server) => server.id);
                final shown = [
                  for (final server in servers)
                    if (_health == null || server.health == _health) server,
                ];
                if (shown.isEmpty) {
                  return page(
                    servers.isEmpty && _query == allServers
                        ? _noServers
                        : _noResults,
                  );
                }
                return AppPageList(
                  padding: padding,
                  header: header,
                  itemCount: shown.length,
                  itemBuilder: (context, index) => _card(shown[index]),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _filters(List<Server> all) {
    final filters = [
      (null, Strings.all),
      (ServerHealth.ok, Strings.healthOk),
      (ServerHealth.warning, Strings.healthWarning),
      (ServerHealth.offline, Strings.healthOffline),
      // The selected one stays, so that it can be left.
      if (_health == ServerHealth.pending ||
          all.any((server) => server.health == ServerHealth.pending))
        (ServerHealth.pending, Strings.filterPending),
    ];
    return FilterChipWrap(
      children: [
        for (final (health, label) in filters)
          AppFilterChip(
            label: label,
            selected: _health == health,
            onTap: () => setState(() => _health = health),
          ),
      ],
    );
  }

  Widget _card(Server server) => ServerSummaryCard(
    key: ValueKey(server.id),
    server: server,
    onTap: () => context.push(AppRoutes.server(server.id)),
    onEdit: () => editServer(server),
  );

  static const _noServers = FeedbackState.empty(
    icon: AppIcons.hardDrives,
    title: Strings.noServers,
    message: Strings.noServersText,
  );

  static const _noResults = FeedbackState.empty(
    icon: AppIcons.search,
    title: Strings.noResults,
    message: Strings.noResultsText,
  );
}
