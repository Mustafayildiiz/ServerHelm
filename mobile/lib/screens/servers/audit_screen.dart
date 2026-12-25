import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/audit_providers.dart';
import '../../providers/member_providers.dart';
import '../../providers/paged_list.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'audit_filter_sheet.dart';

/// 16. Who did what on one server, and what was refused.
class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends ConsumerState<AuditScreen> {
  /// Time without typing before a search starts, as on screen 4.
  static const _searchDelay = Duration(milliseconds: 300);

  final _search = TextEditingController();

  /// The field moves between the content and the header row when the phone is turned.
  final _searchKey = GlobalKey();
  Timer? _typing;

  /// What the list was loaded with. [_search] is ahead of it while the user types.
  String _text = '';
  AuditResult? _result;
  AuditFilter _filter = noAuditFilter;

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _typed() {
    _typing?.cancel();
    _typing = Timer(_searchDelay, _startSearch);
  }

  void _startSearch() {
    _typing?.cancel();
    setState(() => _text = _search.text.trim());
  }

  Future<void> _openFilter() async {
    if (ref.read(auditUsersProvider(widget.serverId)).hasError) {
      ref
        ..invalidate(serverProvider(widget.serverId))
        ..invalidate(membersProvider(widget.serverId));
    }
    final filter = await showAuditFilterSheet(
      context,
      serverId: widget.serverId,
      filter: _filter,
    );
    if (filter != null && mounted) setState(() => _filter = filter);
  }

  @override
  Widget build(BuildContext context) {
    // For the filter sheet, which must not change while it opens. Nothing here shows it.
    ref.listen(auditUsersProvider(widget.serverId), (_, _) {});
    final provider = auditLogProvider((
      serverId: widget.serverId,
      text: _text,
      result: _result,
      filter: _filter,
    ));
    final search = AppSearchBar(
      key: _searchKey,
      hint: Strings.searchAudit,
      controller: _search,
      onChanged: (_) => _typed(),
      onSubmitted: (_) => _startSearch(),
      onFilter: _openFilter,
      filterActive: _filter != noAuditFilter,
    );
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleAudit,
        onBack: () =>
            goBack(context, fallback: AppRoutes.server(widget.serverId)),
      ),
      tool: search,
      startsWithFilters: true,
      builder: (context, padding) => AutoRefresh(
        edgeOffset: padding.top,
        onRefresh: () => ref.read(provider.notifier).refresh(),
        child: Consumer(
          builder: (context, ref, _) {
            final header = [
              if (!AppPage.hasHeaderRow(context)) search,
              _chips(),
            ];
            Widget page(Widget state) => AppPageList(
              padding: padding,
              header: [...header, state],
              itemCount: 0,
              itemBuilder: (_, _) => const SizedBox.shrink(),
            );
            return DataView(
              value: ref.watch(provider),
              errorTitle: Strings.auditFailed,
              onRetry: () => ref.invalidate(provider),
              loadingCards: 3,
              frame: page,
              builder: (context, list) {
                if (list.isEmpty) return page(_empty);
                final entries = _entriesOf(list, ref.watch(clockProvider)());
                return AppPageList(
                  padding: padding,
                  header: header,
                  fullWidth: true,
                  itemCount: entries.length,
                  isJoined: (index) => switch (entries[index]) {
                    _Row(:final isLast) => !isLast,
                    _ => false,
                  },
                  itemBuilder: (_, index) => switch (entries[index]) {
                    _Day(:final title) => SectionHeader(title),
                    final _Row row => _AuditTile(
                      key: ValueKey(row.log.id),
                      row: row,
                    ),
                    _End() => LoadMore(
                      errorTitle: Strings.auditFailed,
                      isLoading: list.isLoadingMore,
                      error: list.moreError,
                      onLoad: () => ref.read(provider.notifier).more(),
                    ),
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _chips() => FilterChipWrap(
    children: [
      for (final (result, label) in const [
        (null, Strings.all),
        (AuditResult.success, Strings.filterSucceeded),
        (AuditResult.denied, Strings.filterDenied),
      ])
        AppFilterChip(
          label: label,
          selected: _result == result,
          onTap: () => setState(() => _result = result),
        ),
    ],
  );

  static const _empty = FeedbackState.empty(
    icon: AppIcons.shieldCheck,
    title: Strings.noAudit,
    message: Strings.noAuditText,
  );
}

/// What the list consists of. The rows of a day are built one by one: a day can have
/// hundreds of them.
sealed class _Entry {
  const _Entry();
}

class _Day extends _Entry {
  const _Day(this.title);

  final String title;
}

class _Row extends _Entry {
  const _Row(this.log, {required this.isFirst, required this.isLast});

  final AuditLog log;
  final bool isFirst;
  final bool isLast;
}

/// Loads the next page.
class _End extends _Entry {
  const _End();
}

/// The loaded pages as one list, so that a day on two pages has one heading.
List<_Entry> _entriesOf(PagedList<AuditLog> list, DateTime now) {
  final logs = list.items;
  final days = [for (final log in logs) formatDayHeading(log.createdAt, now)];
  return [
    for (final (index, log) in logs.indexed) ...[
      if (index == 0 || days[index] != days[index - 1]) _Day(days[index]),
      _Row(
        log,
        isFirst: index == 0 || days[index] != days[index - 1],
        isLast: index == logs.length - 1 || days[index] != days[index + 1],
      ),
    ],
    if (list.hasMore) const _End(),
  ];
}

class _AuditTile extends StatelessWidget {
  const _AuditTile({super.key, required this.row});

  final _Row row;

  @override
  Widget build(BuildContext context) => Keep(
    // The next page brings the same objects again.
    value: (log: row.log, isFirst: row.isFirst, isLast: row.isLast),
    builder: (_, shown) => ListGroupRow(
      isFirst: shown.isFirst,
      isLast: shown.isLast,
      child: AuditRow(
        actorName: shown.log.actor?.displayName,
        sentence: auditSentence(shown.log),
        detail: formatClock(shown.log.createdAt),
        badge: auditBadge(shown.log.result),
      ),
    ),
  );
}
