import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import 'app_providers.dart';
import 'member_providers.dart';
import 'paged_list.dart';
import 'server_providers.dart';

// 16. Audit log.

/// What the filter sheet chooses. [start] and [end] are days of the phone at 00:00, and
/// both of them count. `null` stands for all.
typedef AuditFilter = ({DateTime? start, DateTime? end, String? userId});

const AuditFilter noAuditFilter = (start: null, end: null, userId: null);

/// The part of the audit log of a server that is asked for. An empty [text] is no search.
typedef AuditQuery = ({
  String serverId,
  String text,
  AuditResult? result,
  AuditFilter filter,
});

/// The audit log, newest first.
final auditLogProvider = AsyncNotifierProvider.autoDispose
    .family<AuditLogList, PagedList<AuditLog>, AuditQuery>(AuditLogList.new);

class AuditLogList extends PagedNotifier<AuditLog> {
  AuditLogList(this._query);

  final AuditQuery _query;

  @override
  Future<PagedList<AuditLog>> build() {
    ref.watch(repositoriesProvider);
    return loadFirstPage();
  }

  @override
  Future<Paged<AuditLog>> load({String? cursor, int? limit}) {
    final (:serverId, :text, :result, :filter) = _query;
    return ref
        .read(repositoriesProvider)
        .audit
        .logs(
          serverId,
          query: text.isEmpty ? null : text,
          result: result,
          userId: filter.userId,
          from: filter.start,
          // The backend leaves out this moment itself.
          to: switch (filter.end) {
            final end? => DateTime(end.year, end.month, end.day + 1),
            null => null,
          },
          cursor: cursor,
          limit: limit,
        );
  }

  @override
  String idOf(AuditLog item) => item.id;
}

/// The members that the audit log can be filtered by, `null` when the user may not see
/// them.
final auditUsersProvider = FutureProvider.autoDispose
    .family<List<Member>?, String>((ref, serverId) async {
      final server = await ref.watch(serverProvider(serverId).future);
      return server.can(Capability.memberManage)
          ? ref.watch(membersProvider(serverId).future)
          : null;
    });
