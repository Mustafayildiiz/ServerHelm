import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/strings.dart';
import '../models/models.dart';
import '../services/api_exception.dart';
import '../services/notification_permission.dart';
import 'app_providers.dart';
import 'auth_providers.dart';
import 'form_notifier.dart';
import 'paged_list.dart';
import 'server_providers.dart';

// 11. Notifications.

final notificationsProvider =
    AsyncNotifierProvider.autoDispose<
      NotificationList,
      PagedList<AppNotification>
    >(NotificationList.new);

/// It also keeps [unreadCountProvider] up to date, which every answer contains.
class NotificationList extends PagedNotifier<AppNotification> {
  @override
  Future<PagedList<AppNotification>> build() {
    ref.watch(repositoriesProvider);
    return loadFirstPage();
  }

  @override
  Future<Paged<AppNotification>> load({String? cursor, int? limit}) async {
    final asked = version;
    final page = await ref
        .read(repositoriesProvider)
        .notifications
        .notifications(cursor: cursor, limit: limit);
    if (isCurrent(asked)) _setUnread((_) => page.unreadCount);
    return Paged(items: page.items, nextCursor: page.nextCursor);
  }

  @override
  String idOf(AppNotification item) => item.id;

  void _setUnread(int Function(int count) change) {
    if (!ref.read(unreadCountProvider.exists)) return;
    final count = ref.read(unreadCountProvider).value ?? 0;
    ref.read(unreadCountProvider.notifier).set(change(count));
  }

  void _put(AppNotification notification) => change(
    (items) => [
      for (final item in items)
        item.id == notification.id ? notification : item,
    ],
  );

  /// Shows [notification] as read at once. If the backend cannot be told, it is unread
  /// again and the error goes to the caller.
  Future<void> markRead(AppNotification notification) async {
    if (notification.readAt != null) return;
    _put(notification.withReadAt(ref.read(clockProvider)()));
    _setUnread((count) => count > 0 ? count - 1 : 0);
    try {
      await ref
          .read(repositoriesProvider)
          .notifications
          .markRead(notification.id);
    } on ApiException {
      if (ref.mounted) {
        _put(notification);
        _setUnread((count) => count + 1);
      }
      rethrow;
    }
  }

  /// The backend has marked everything as read.
  void allRead() {
    final now = ref.read(clockProvider)();
    change(
      (items) => [
        for (final item in items)
          item.readAt == null ? item.withReadAt(now) : item,
      ],
    );
    _setUnread((_) => 0);
  }
}

/// "Tümünü okundu yap".
final readAllProvider = NotifierProvider.autoDispose<AllReader, FormStatus>(
  AllReader.new,
);

class AllReader extends FormNotifier<void> {
  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(void values) async {
    await ref.read(repositoriesProvider).notifications.markAllRead();
    if (!ref.mounted) return;
    ref.read(notificationsProvider.notifier).allRead();
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

// 17. Preferences.

/// Name of the form field in docs/11. The message about the quiet hours is about both
/// times.
abstract final class PreferenceFields {
  static const quietStart = 'quiet_start';

  /// For a message that belongs to no field. A sheet covers snackbars.
  static const form = '';
}

/// What "Sessiz saatler" starts with (docs/17, 17).
const defaultQuietHours = (start: '23:00', end: '07:00');

typedef QuietHours = ({String start, String end});

extension PreferenceQuietHours on NotificationPreference {
  /// `null` when they are off.
  QuietHours? get quietHours => switch ((quietStart, quietEnd)) {
    (final start?, final end?) => (start: start, end: end),
    _ => null,
  };
}

final preferencesProvider =
    AsyncNotifierProvider.autoDispose<Preferences, NotificationPreferences>(
      Preferences.new,
    );

class Preferences extends AsyncNotifier<NotificationPreferences> {
  /// The last quiet hours of the user, for switching them off and on again.
  QuietHours lastQuietHours = defaultQuietHours;

  @override
  Future<NotificationPreferences> build() async {
    final preferences = await ref
        .watch(repositoriesProvider)
        .notifications
        .preferences();
    _remember(preferences.general);
    return preferences;
  }

  void _remember(NotificationPreference general) =>
      lastQuietHours = general.quietHours ?? lastQuietHours;

  void putGeneral(NotificationPreference preference) {
    _remember(preference);
    if (state.value case final shown?) {
      state = AsyncData(
        NotificationPreferences(general: preference, servers: shown.servers),
      );
    }
  }

  /// `null` when the server follows the general preference again.
  void putServer(
    String serverId,
    String serverName,
    NotificationPreference? preference,
  ) {
    final shown = state.value;
    if (shown == null) return;
    state = AsyncData(
      NotificationPreferences(
        general: shown.general,
        servers: [
          for (final server in shown.servers)
            if (server.serverId != serverId) server,
          if (preference != null)
            ServerNotificationPreference(
              serverId: serverId,
              serverName: serverName,
              preference: preference,
            ),
        ],
      ),
    );
  }
}

/// Saves the general preference from a switch on screen 17. The switches wait for each
/// other, because each of them sends the whole object.
final togglePreferenceProvider =
    NotifierProvider.autoDispose<PreferenceToggler, FormStatus>(
      PreferenceToggler.new,
    );

class PreferenceToggler extends FormNotifier<NotificationPreference> {
  /// What the switches show while the request runs. After an error they go back.
  NotificationPreference? wanted;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(NotificationPreference preference) async {
    wanted = preference;
    final saved = await ref
        .read(repositoriesProvider)
        .notifications
        .updateGeneralPreference(preference);
    if (ref.mounted) ref.read(preferencesProvider.notifier).putGeneral(saved);
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

/// What the sheet "Bildirim tercihleri" saves. Without a [server] it is the general
/// preference. A server without a [preference] follows the general one.
typedef PreferenceValues = ({
  ({String id, String name})? server,
  NotificationPreference? preference,
});

final savePreferenceProvider =
    NotifierProvider.autoDispose<PreferenceSaver, FormStatus>(
      PreferenceSaver.new,
    );

class PreferenceSaver extends FormNotifier<PreferenceValues> {
  @override
  Set<String> get fields => const {PreferenceFields.quietStart};

  @override
  Map<String, String> validate(PreferenceValues values) => {
    if (values.preference?.quietHours case (:final start, :final end)
        when start == end)
      PreferenceFields.quietStart: Strings.errorQuietHours,
  };

  @override
  Future<void> send(PreferenceValues values) async {
    final repository = ref.read(repositoriesProvider).notifications;
    final (:server, :preference) = values;
    if (server == null) {
      final saved = await repository.updateGeneralPreference(preference!);
      if (ref.mounted) ref.read(preferencesProvider.notifier).putGeneral(saved);
      return;
    }
    final saved = preference == null
        ? null
        : await repository.updateServerPreference(server.id, preference);
    if (preference == null) await repository.deleteServerPreference(server.id);
    if (!ref.mounted) return;
    ref
        .read(preferencesProvider.notifier)
        .putServer(server.id, server.name, saved);
  }

  /// The sheet would cover a snackbar. It closes only when nothing can be changed.
  @override
  Map<String, String> fieldErrors(ApiException error) {
    final known = super.fieldErrors(error);
    return switch (error.code) {
      _ when known.isNotEmpty => known,
      ApiErrorCode.forbidden || ApiErrorCode.notFound => const {},
      _ => {PreferenceFields.form: error.message},
    };
  }
}

final notificationPermissionProvider = Provider(
  (_) => const NotificationPermission(),
);

/// Whether Android shows notifications of the app.
final notificationsAllowedProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(notificationPermissionProvider).isAllowed(),
);

// 17. Account.

final editProfileProvider =
    NotifierProvider.autoDispose<ProfileEditor, FormStatus>(ProfileEditor.new);

/// Takes the name.
class ProfileEditor extends FormNotifier<String> {
  @override
  Set<String> get fields => const {AuthFields.displayName};

  @override
  Map<String, String> validate(String values) => {
    AuthFields.displayName: ?validateDisplayName(values),
  };

  @override
  Future<void> send(String values) =>
      ref.read(authServiceProvider).updateDisplayName(values);

  /// Every message goes below the only field: a snackbar would be behind the sheet.
  @override
  Map<String, String> fieldErrors(ApiException error) {
    final own = super.fieldErrors(error);
    return own.isEmpty ? {AuthFields.displayName: error.message} : own;
  }
}

typedef PasswordValues = ({String current, String fresh});

final changePasswordProvider =
    NotifierProvider.autoDispose<PasswordChanger, FormStatus>(
      PasswordChanger.new,
    );

class PasswordChanger extends FormNotifier<PasswordValues> {
  static const current = 'current_password';
  static const fresh = 'new_password';

  @override
  Set<String> get fields => const {current, fresh};

  @override
  Map<String, String> validate(PasswordValues values) => {
    fresh: ?validatePassword(values.fresh),
  };

  @override
  Future<void> send(PasswordValues values) => ref
      .read(repositoriesProvider)
      .account
      .changePassword(
        currentPassword: values.current,
        newPassword: values.fresh,
      );

  /// Every message goes below a field: a snackbar would be behind the sheet. A wrong
  /// password is the usual one, and it is about the first field.
  @override
  Map<String, String> fieldErrors(ApiException error) {
    final own = super.fieldErrors(error);
    return own.isEmpty ? {current: error.message} : own;
  }
}
