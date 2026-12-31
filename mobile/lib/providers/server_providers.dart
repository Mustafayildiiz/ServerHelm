import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/strings.dart';
import '../core/wait.dart';
import '../models/models.dart';
import '../services/api_exception.dart';
import '../services/qr_scanner.dart';
import 'app_providers.dart';
import 'form_notifier.dart';

/// Names of the form fields in docs/11.
abstract final class ServerFields {
  static const name = 'name';
  static const description = 'description';
  static const code = 'code';
}

/// The servers of the user whose name contains a text. [allServers] is every server.
final serversProvider = FutureProvider.autoDispose.family<List<Server>, String>(
  (ref, query) => ref
      .watch(repositoriesProvider)
      .servers
      .servers(query: query == allServers ? null : query),
);

const allServers = '';

/// The newest alerts that are not resolved, for screen 3.
final latestAlertsProvider = FutureProvider.autoDispose<List<Alert>>((
  ref,
) async {
  final page = await ref
      .watch(repositoriesProvider)
      .alerts
      .alerts(statuses: {AlertStatus.open, AlertStatus.acknowledged});
  return page.items;
});

/// Unread notifications, for the dot on the bell of the root screens.
final unreadCountProvider = AsyncNotifierProvider.autoDispose<UnreadCount, int>(
  UnreadCount.new,
);

class UnreadCount extends AsyncNotifier<int> {
  @override
  Future<int> build() async {
    final page = await ref
        .watch(repositoriesProvider)
        .notifications
        .notifications(limit: 1);
    return page.unreadCount;
  }

  /// Shows a number that came with something else, without asking for it again.
  void set(int count) => state = AsyncData(count);
}

/// The server that was paired last. Its agent fetches the key a moment later, and until
/// then the backend still calls the server unpaired.
final pairedServerProvider =
    NotifierProvider<PairedServer, ({String id, Wait wait})?>(PairedServer.new);

class PairedServer extends Notifier<({String id, Wait wait})?> {
  /// How long to wait for the agent (docs/17, 5).
  static const _patience = Duration(seconds: 60);

  @override
  ({String id, Wait wait})? build() => null;

  void set(String id) =>
      state = (id: id, wait: Wait(ref.read(clockProvider)(), _patience));

  void clear() => state = null;
}

/// The wait for the agent of a server that was just paired, otherwise `null`.
final agentWaitProvider = Provider.autoDispose.family<Wait?, String>((ref, id) {
  final paired = ref.watch(pairedServerProvider);
  return paired?.id == id ? paired?.wait : null;
});

// 5. Add and pair.

typedef ServerValues = ({String name, String description});

/// Checks of docs/18, Alan doğrulama. Lengths are counted like in the backend.
Map<String, String> validateServer(ServerValues values) => {
  if (values.name.isEmpty || values.name.runes.length > 60)
    ServerFields.name: Strings.errorServerName,
  if (values.description.runes.length > 200)
    ServerFields.description: Strings.errorServerDescription,
};

final addServerProvider =
    NotifierProvider.autoDispose<AddServerNotifier, FormStatus>(
      AddServerNotifier.new,
    );

class AddServerNotifier extends FormNotifier<ServerValues> {
  /// The new server, once the form was sent.
  late final String serverId;

  @override
  Set<String> get fields => const {ServerFields.name, ServerFields.description};

  @override
  Map<String, String> validate(ServerValues values) => validateServer(values);

  @override
  Future<void> send(ServerValues values) async {
    final server = await ref
        .read(repositoriesProvider)
        .servers
        .create(
          name: values.name,
          description: values.description.isEmpty ? null : values.description,
        );
    serverId = server.id;
  }
}

final qrScannerProvider = Provider<QrScanner>((_) => const CameraQrScanner());

/// Pairs the server with this id.
final pairServerProvider = NotifierProvider.autoDispose
    .family<PairServerNotifier, FormStatus, String>(PairServerNotifier.new);

class PairServerNotifier extends FormNotifier<String> {
  PairServerNotifier(this._serverId);

  final String _serverId;

  @override
  Set<String> get fields => const {ServerFields.code};

  @override
  Future<void> send(String code) async {
    final paired = ref.read(pairedServerProvider.notifier);
    await ref.read(repositoriesProvider).servers.pair(_serverId, code);
    paired.set(_serverId);
  }

  @override
  Map<String, String> fieldErrors(ApiException error) =>
      error.code == ApiErrorCode.pairingCodeInvalid
      ? {ServerFields.code: error.message}
      : super.fieldErrors(error);
}

// 6. Detail.

final serverProvider = FutureProvider.autoDispose.family<Server, String>(
  (ref, id) => ref.watch(repositoriesProvider).servers.server(id),
);

/// Commands that wait for the agent of a server. The backend leaves out those of others
/// when the user may not see them.
final queuedCommandsProvider = FutureProvider.autoDispose
    .family<List<Command>, String>((ref, serverId) async {
      final page = await ref
          .watch(repositoriesProvider)
          .services
          .commands(serverId, statuses: {CommandStatus.queued});
      return page.items;
    });

final editServerProvider = NotifierProvider.autoDispose
    .family<EditServerNotifier, FormStatus, String>(EditServerNotifier.new);

class EditServerNotifier extends FormNotifier<ServerValues> {
  EditServerNotifier(this._serverId);

  final String _serverId;

  @override
  Set<String> get fields => const {ServerFields.name, ServerFields.description};

  @override
  Map<String, String> validate(ServerValues values) => validateServer(values);

  @override
  Future<void> send(ServerValues values) => ref
      .read(repositoriesProvider)
      .servers
      .update(_serverId, name: values.name, description: values.description);

  /// The sheet would cover a snackbar. It closes only when nothing can be changed.
  @override
  Map<String, String> fieldErrors(ApiException error) {
    final known = super.fieldErrors(error);
    return switch (error.code) {
      _ when known.isNotEmpty => known,
      ApiErrorCode.forbidden || ApiErrorCode.notFound => const {},
      _ => {ServerFields.name: error.message},
    };
  }
}

enum ServerAction { revokeAgent, delete }

/// Runs one confirmed action on the server with this id.
final serverActionProvider = NotifierProvider.autoDispose
    .family<ServerActionNotifier, FormStatus, String>(ServerActionNotifier.new);

class ServerActionNotifier extends FormNotifier<ServerAction> {
  ServerActionNotifier(this._serverId);

  final String _serverId;
  bool _deleted = false;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(ServerAction action) async {
    final servers = ref.read(repositoriesProvider).servers;
    final paired = ref.read(pairedServerProvider.notifier);
    switch (action) {
      case ServerAction.revokeAgent:
        await servers.revokeAgent(_serverId);
        paired.clear();
      case ServerAction.delete:
        await servers.delete(_serverId);
        _deleted = true;
    }
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => FormStatus(busy: _deleted);
}

// 7. Metrics.

final metricsProvider = FutureProvider.autoDispose
    .family<Metrics, ({String serverId, MetricsRange range})>(
      (ref, key) => ref
          .watch(repositoriesProvider)
          .servers
          .metrics(key.serverId, key.range),
    );

/// The last 24 hours for screen 3. On its own, because it is loaded less often there than
/// screen 7 needs it.
final lastDayProvider = FutureProvider.autoDispose.family<Metrics, String>(
  (ref, serverId) => ref
      .watch(repositoriesProvider)
      .servers
      .metrics(serverId, MetricsRange.day),
);

// 15. Reports.

/// The summary of the last [days] of a server: 7, 30 or 90.
final reportProvider = FutureProvider.autoDispose
    .family<Report, ({String serverId, int days})>(
      (ref, key) => ref
          .watch(repositoriesProvider)
          .servers
          .report(key.serverId, days: key.days),
    );
