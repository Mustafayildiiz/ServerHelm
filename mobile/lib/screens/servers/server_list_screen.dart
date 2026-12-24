import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../root_top_bar.dart';
import 'server_summary_card.dart';

/// What another screen wants to see on the list. The list stays alive behind the other
/// destinations, so every request has to be a new object: asking twice works too.
class ServerListRequest {
  /// Only servers with [health], without a search text.
  ServerListRequest.filter(ServerHealth this.health);

  /// The search field with the keyboard.
  ServerListRequest.search() : health = null;

  final ServerHealth? health;
}

/// 4. All servers of the user, with search and filters.
class ServerListScreen extends ConsumerStatefulWidget {
  const ServerListScreen({super.key, this.request});

  final ServerListRequest? request;

  @override
  ConsumerState<ServerListScreen> createState() => _ServerListScreenState();
}

class _ServerListScreenState extends ConsumerState<ServerListScreen> {
  /// Time without typing before a search starts (docs/17, 4).
  static const _searchDelay = Duration(milliseconds: 300);

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _typing;

  /// What the list was loaded with. [_search] is ahead of it while the user types.
  String _query = allServers;
  ServerHealth? _health;

  @override
  void initState() {
    super.initState();
    if (widget.request case final request?) _follow(request);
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
    if (request != null && request != oldWidget.request) _follow(request);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _follow(ServerListRequest request) {
    if (request.health case final health?) {
      _typing?.cancel();
      _search.clear();
      _query = allServers;
      _health = health;
      return;
    }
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
    // The filters depend on every server, not only on the ones that were found.
    final all = ref.watch(serversProvider(allServers)).value ?? const [];

    return AppPage(
      topBar: rootTopBar(context, ref),
      floatingButton: GlassFab(
        label: Strings.titleAddServer,
        onPressed: _openMenu,
      ),
      builder: (context, padding) {
        Widget page(List<Widget> cards) => AppPageColumns(
          padding: padding,
          leading: [
            const PageTitle(Strings.navServers),
            AppSearchBar(
              hint: Strings.searchServers,
              controller: _search,
              focusNode: _searchFocus,
              onChanged: (_) => _typed(),
              onSubmitted: (_) => _startSearch(),
            ),
            if (all.isNotEmpty) _filters(all),
            ...cards.take(1),
          ],
          trailing: cards.skip(1).toList(),
        );

        return AutoRefresh(
          every: AutoRefresh.usual,
          edgeOffset: padding.top,
          onRefresh: _refresh,
          child: DataView(
            value: ref.watch(serversProvider(_query)),
            errorTitle: Strings.serversFailed,
            onRetry: () => ref.invalidate(serversProvider(_query)),
            loadingCards: 3,
            frame: (state) => page([state]),
            builder: (context, servers) => page(_cards(servers)),
          ),
        );
      },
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

  List<Widget> _cards(List<Server> servers) {
    final shown = [
      for (final server in servers)
        if (_health == null || server.health == _health) server,
    ];
    if (shown.isNotEmpty) {
      return [
        for (final server in shown)
          ServerSummaryCard(
            key: ValueKey(server.id),
            server: server,
            onTap: () => context.push(AppRoutes.server(server.id)),
          ),
      ];
    }
    return [
      if (servers.isEmpty && _query == allServers)
        const FeedbackState.empty(
          icon: AppIcons.hardDrives,
          title: Strings.noServers,
          message: Strings.noServersText,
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
