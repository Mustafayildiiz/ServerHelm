import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/strings.dart';
import '../models/models.dart';
import '../services/api_exception.dart';
import '../services/share_sheet.dart';
import 'app_providers.dart';
import 'form_notifier.dart';
import 'server_providers.dart';

// 12. Members.

final membersProvider = AsyncNotifierProvider.autoDispose
    .family<Members, List<Member>, String>(Members.new);

class Members extends AsyncNotifier<List<Member>> {
  Members(this._serverId);

  final String _serverId;

  @override
  Future<List<Member>> build() =>
      ref.watch(repositoriesProvider).members.members(_serverId);

  /// Shows a change that the backend has confirmed, without loading the list again.
  void put(Member member) => _change(
    (members) => [
      for (final old in members) old.userId == member.userId ? member : old,
    ],
  );

  void drop(String userId) => _change(
    (members) => [
      for (final member in members)
        if (member.userId != userId) member,
    ],
  );

  void _change(List<Member> Function(List<Member> members) change) {
    if (state.value case final members?) state = AsyncData(change(members));
  }
}

/// The members, and the server for the roles that the user may give.
final memberPageProvider = FutureProvider.autoDispose
    .family<({Server server, List<Member> members}), String>((ref, id) async {
      final server = ref.watch(serverProvider(id).future);
      final members = ref.watch(membersProvider(id).future);
      await Future.wait([server, members]);
      return (server: await server, members: await members);
    });

/// Another role for a member, or the end of the membership when [role] is `null`.
typedef MemberChange = ({String userId, Role? role});

/// Changes one member of the server with this id at a time.
final memberChangeProvider = NotifierProvider.autoDispose
    .family<MemberChanger, FormStatus, String>(MemberChanger.new);

class MemberChanger extends FormNotifier<MemberChange> {
  MemberChanger(this._serverId);

  final String _serverId;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(MemberChange change) async {
    final repository = ref.read(repositoriesProvider).members;
    final (:userId, :role) = change;
    if (role != null) {
      final member = await repository.changeRole(_serverId, userId, role);
      if (!ref.mounted) return;
      ref.read(membersProvider(_serverId).notifier).put(member);
    } else {
      await repository.remove(_serverId, userId);
      if (!ref.mounted) return;
      ref.read(membersProvider(_serverId).notifier).drop(userId);
      // For `member_count` on screen 6.
      ref.invalidate(serverProvider(_serverId));
    }
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

// 13. Service permissions.

typedef MemberKey = ({String serverId, String userId});

/// What an operator may be allowed to do with a service.
enum ServiceRight { start, stop, restart, logs }

extension ServiceRights on ServicePermission {
  bool has(ServiceRight right) => switch (right) {
    ServiceRight.start => canStart,
    ServiceRight.stop => canStop,
    ServiceRight.restart => canRestart,
    ServiceRight.logs => canLogs,
  };

  ServicePermission withRight(ServiceRight right, bool value) =>
      switch (right) {
        ServiceRight.start => copyWith(canStart: value),
        ServiceRight.stop => copyWith(canStop: value),
        ServiceRight.restart => copyWith(canRestart: value),
        ServiceRight.logs => copyWith(canLogs: value),
      };
}

/// The permissions as they are stored.
final servicePermissionsProvider = AsyncNotifierProvider.autoDispose
    .family<ServicePermissions, List<ServicePermission>, MemberKey>(
      ServicePermissions.new,
    );

class ServicePermissions extends AsyncNotifier<List<ServicePermission>> {
  ServicePermissions(this._key);

  final MemberKey _key;

  @override
  Future<List<ServicePermission>> build() => ref
      .watch(repositoriesProvider)
      .members
      .permissions(_key.serverId, _key.userId);

  void put(List<ServicePermission> permissions) =>
      state = AsyncData(permissions);
}

/// The permissions together with the member they belong to.
final permissionPageProvider = FutureProvider.autoDispose
    .family<({Member member, List<ServicePermission> permissions}), MemberKey>((
      ref,
      key,
    ) async {
      final members = ref.watch(membersProvider(key.serverId).future);
      final permissions = ref.watch(servicePermissionsProvider(key).future);
      await Future.wait([members, permissions]);
      for (final member in await members) {
        if (member.userId == key.userId) {
          return (member: member, permissions: await permissions);
        }
      }
      // Removed between the two answers.
      throw const ApiException(ApiErrorCode.notFound, Strings.errorNoAccess);
    });

/// Switches that were moved but not saved. They are kept apart from the stored values,
/// so that loading those again does not undo them.
final permissionDraftProvider = NotifierProvider.autoDispose
    .family<
      PermissionDraft,
      Map<(String serviceId, ServiceRight right), bool>,
      MemberKey
    >((_) => PermissionDraft());

class PermissionDraft
    extends Notifier<Map<(String serviceId, ServiceRight right), bool>> {
  @override
  Map<(String, ServiceRight), bool> build() => const {};

  void set(String serviceId, ServiceRight right, bool value) =>
      state = {...state, (serviceId, right): value};

  void clear() => state = const {};
}

/// What screen 13 shows and "Kaydet" sends.
@immutable
class EditedPermissions {
  const EditedPermissions({
    this.permissions = const [],
    this.hasChanges = false,
    this.isEditable = false,
  });

  /// Every service of the server, because one that is not sent loses its permissions.
  final List<ServicePermission> permissions;
  final bool hasChanges;

  /// Only operators have service permissions (docs/06).
  final bool isEditable;

  ServicePermission? operator [](String serviceId) => permissions
      .where((permission) => permission.serviceId == serviceId)
      .firstOrNull;
}

final editedPermissionsProvider = Provider.autoDispose
    .family<EditedPermissions, MemberKey>((ref, key) {
      final draft = ref.watch(permissionDraftProvider(key));
      // Not from [permissionPageProvider]: that one keeps its old value until both
      // answers are there, and "Kaydet" would send permissions from before the last save.
      final stored = ref.watch(servicePermissionsProvider(key)).value;
      final member = ref
          .watch(membersProvider(key.serverId))
          .value
          ?.where((member) => member.userId == key.userId)
          .firstOrNull;
      if (stored == null || member == null) return const EditedPermissions();
      final editable = member.canEdit && member.role == Role.operator;
      var changed = false;
      ServicePermission edited(ServicePermission permission) {
        for (final right in ServiceRight.values) {
          final value = draft[(permission.serviceId, right)];
          if (value == null || value == permission.has(right)) continue;
          permission = permission.withRight(right, value);
          changed = true;
        }
        return permission;
      }

      final permissions = [...stored.map(edited)];
      return EditedPermissions(
        permissions: permissions,
        hasChanges: changed && editable,
        isEditable: editable,
      );
    });

final savePermissionsProvider = NotifierProvider.autoDispose
    .family<PermissionSaver, FormStatus, MemberKey>(PermissionSaver.new);

class PermissionSaver extends FormNotifier<List<ServicePermission>> {
  PermissionSaver(this._key);

  final MemberKey _key;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(List<ServicePermission> values) async {
    final saved = await ref
        .read(repositoriesProvider)
        .members
        .updatePermissions(_key.serverId, _key.userId, values);
    if (!ref.mounted) return;
    ref.read(servicePermissionsProvider(_key).notifier).put(saved);
    ref.read(permissionDraftProvider(_key).notifier).clear();
    // For `permitted_service_count` on screen 12.
    ref.invalidate(membersProvider(_key.serverId));
  }

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

// 14. Create an invite.

abstract final class InviteFields {
  static const maxUses = 'max_uses';
  static const code = 'code';
}

final invitesProvider = AsyncNotifierProvider.autoDispose
    .family<Invites, List<Invite>, String>(Invites.new);

class Invites extends AsyncNotifier<List<Invite>> {
  Invites(this._serverId);

  final String _serverId;

  @override
  Future<List<Invite>> build() =>
      ref.watch(repositoriesProvider).invites.invites(_serverId);

  void drop(String id) {
    if (state.value case final invites?) {
      state = AsyncData([
        for (final invite in invites)
          if (invite.id != id) invite,
      ]);
    }
  }
}

/// The usable invites, and the server for the roles that the user may give.
final invitePageProvider = FutureProvider.autoDispose
    .family<({Server server, List<Invite> invites}), String>((ref, id) async {
      final server = ref.watch(serverProvider(id).future);
      final invites = ref.watch(invitesProvider(id).future);
      await Future.wait([server, invites]);
      return (server: await server, invites: await invites);
    });

/// [uses] is what was typed.
typedef InviteValues = ({Role role, int days, String uses});

final createInviteProvider = NotifierProvider.autoDispose
    .family<InviteCreator, FormStatus, String>(InviteCreator.new);

class InviteCreator extends FormNotifier<InviteValues> {
  InviteCreator(this._serverId);

  final String _serverId;
  CreatedInvite? _created;

  /// Hands over the new invite and forgets it: it holds the code.
  CreatedInvite takeCreated() {
    final created = _created!;
    _created = null;
    return created;
  }

  @override
  Set<String> get fields => const {InviteFields.maxUses};

  static int? _uses(InviteValues values) => switch (int.tryParse(values.uses)) {
    final uses? when uses >= 1 && uses <= 50 => uses,
    _ => null,
  };

  @override
  Map<String, String> validate(InviteValues values) => {
    if (_uses(values) == null) InviteFields.maxUses: Strings.errorMaxUses,
  };

  @override
  Future<void> send(InviteValues values) async {
    _created = await ref
        .read(repositoriesProvider)
        .invites
        .create(
          _serverId,
          role: values.role,
          expiresInDays: values.days,
          maxUses: _uses(values)!,
        );
    if (ref.mounted) ref.invalidate(invitesProvider(_serverId));
  }

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

/// Revokes the invites of the server with this id, by their id.
final revokeInviteProvider = NotifierProvider.autoDispose
    .family<InviteRevoker, FormStatus, String>(InviteRevoker.new);

class InviteRevoker extends FormNotifier<String> {
  InviteRevoker(this._serverId);

  final String _serverId;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(String inviteId) async {
    await ref.read(repositoriesProvider).invites.revoke(_serverId, inviteId);
    if (!ref.mounted) return;
    ref.read(invitesProvider(_serverId).notifier).drop(inviteId);
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

final shareSheetProvider = Provider((_) => const ShareSheet());

// 25. Accept an invite. The forms take the code without dashes.

/// Why the code cannot be used. It is shown below the code (docs/17, 25).
Map<String, String> _codeErrors(ApiException error) => switch (error.code) {
  ApiErrorCode.inviteNotFound ||
  ApiErrorCode.inviteExpired ||
  ApiErrorCode.inviteRevoked ||
  ApiErrorCode.inviteExhausted => {InviteFields.code: error.message},
  _ => const {},
};

final previewInviteProvider =
    NotifierProvider.autoDispose<InvitePreviewer, FormStatus>(
      InvitePreviewer.new,
    );

class InvitePreviewer extends FormNotifier<String> {
  /// The answer, once the form was sent.
  late InvitePreview preview;

  @override
  Set<String> get fields => const {InviteFields.code};

  @override
  Future<void> send(String code) async =>
      preview = await ref.read(repositoriesProvider).invites.preview(code);

  @override
  Map<String, String> fieldErrors(ApiException error) => {
    ...super.fieldErrors(error),
    ..._codeErrors(error),
  };

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

final acceptInviteProvider =
    NotifierProvider.autoDispose<InviteAccepter, FormStatus>(
      InviteAccepter.new,
    );

class InviteAccepter extends FormNotifier<String> {
  /// The server that was joined, once the form was sent.
  late Server server;

  /// The backend refused because the user is a member already.
  bool isMember = false;

  @override
  Set<String> get fields => const {InviteFields.code};

  @override
  Future<void> send(String code) async {
    isMember = false;
    try {
      server = await ref.read(repositoriesProvider).invites.accept(code);
    } finally {
      // Also after an error: the answer may have got lost on the way.
      if (ref.mounted) ref.invalidate(serversProvider);
    }
  }

  @override
  Map<String, String> fieldErrors(ApiException error) => {
    ...super.fieldErrors(error),
    ..._codeErrors(error),
  };

  @override
  bool explains(ApiException error) =>
      isMember = error.code == ApiErrorCode.alreadyMember;
}
