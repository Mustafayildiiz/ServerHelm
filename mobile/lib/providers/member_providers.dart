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

/// Removes one member of the server with this id at a time.
final removeMemberProvider = NotifierProvider.autoDispose
    .family<MemberRemover, FormStatus, String>(MemberRemover.new);

class MemberRemover extends FormNotifier<String> {
  MemberRemover(this._serverId);

  final String _serverId;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(String userId) async {
    await ref.read(repositoriesProvider).members.remove(_serverId, userId);
    if (!ref.mounted) return;
    ref.read(membersProvider(_serverId).notifier).drop(userId);
    // For `member_count` on screen 6.
    ref.invalidate(serverProvider(_serverId));
  }

  /// No button shows a countdown here, so the next try asks the backend again.
  @override
  void startWait(Duration time) {}

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

// 13. Permissions of a member.

typedef MemberKey = ({String serverId, String userId});

/// The permissions as they are stored.
final memberPermissionsProvider = AsyncNotifierProvider.autoDispose
    .family<StoredPermissions, MemberPermissions, MemberKey>(
      StoredPermissions.new,
    );

class StoredPermissions extends AsyncNotifier<MemberPermissions> {
  StoredPermissions(this._key);

  final MemberKey _key;

  @override
  Future<MemberPermissions> build() => ref
      .watch(repositoriesProvider)
      .members
      .permissions(_key.serverId, _key.userId);

  void put(MemberPermissions permissions) => state = AsyncData(permissions);
}

/// What was changed but not saved. It is kept apart from the stored values, so that
/// loading those again does not undo it.
@immutable
class PermissionChanges {
  const PermissionChanges({this.role, this.grants = const {}, this.terminal});

  final Role? role;

  /// By code.
  final Map<String, PermissionGrant> grants;

  /// `null` as long as it was not changed.
  final bool? terminal;
}

final permissionDraftProvider = NotifierProvider.autoDispose
    .family<PermissionDraft, PermissionChanges, MemberKey>(
      (_) => PermissionDraft(),
    );

class PermissionDraft extends Notifier<PermissionChanges> {
  @override
  PermissionChanges build() => const PermissionChanges();

  void set(PermissionGrant grant) => state = PermissionChanges(
    role: state.role,
    grants: {...state.grants, grant.code: grant},
    // The backend closes the terminal with it. Switching it on again does not bring the
    // terminal back.
    terminal: grant.code == Capability.memberManage.code && grant.isOff
        ? false
        : state.terminal,
  );

  void setTerminal({required bool allowed}) => state = PermissionChanges(
    role: state.role,
    grants: state.grants,
    terminal: allowed,
  );

  /// Gives the member exactly what [preset] holds.
  void choose(PermissionPreset preset, Iterable<String> codes) =>
      state = PermissionChanges(
        role: preset.role,
        grants: {for (final code in codes) code: preset.grantOf(code)},
        terminal: false,
      );

  void clear() => state = const PermissionChanges();
}

/// What screen 13 shows and "Kaydet" sends: the stored permissions with the draft on top.
@immutable
class EditedPermissions {
  const EditedPermissions._(
    this.stored,
    this.role,
    this.grants,
    this._wantsTerminal,
  );

  /// A change that the user may not make any more, after the stored values were loaded
  /// again, is left out. Nothing on the screen could take it back.
  factory EditedPermissions(MemberPermissions stored, PermissionChanges draft) {
    if (!stored.member.canEdit) draft = const PermissionChanges();
    final role = draft.role;
    return EditedPermissions._(
      stored,
      role != null && _presetOf(stored, role)?.assignable == true
          ? role
          : stored.member.role,
      [
        for (final grant in stored.grants)
          switch (draft.grants[grant.code]) {
            final changed?
                when _find(stored.grantable, grant.code).covers(changed) =>
              changed,
            _ => grant,
          },
      ],
      switch (stored.terminal) {
        null => false,
        TerminalGrant(:final canChange, :final allowed) =>
          canChange ? draft.terminal ?? allowed : allowed,
      },
    );
  }

  final MemberPermissions stored;
  final Role role;
  final List<PermissionGrant> grants;
  final bool _wantsTerminal;

  /// Only who manages members may have it.
  bool get terminal => _wantsTerminal && grant(Capability.memberManage).isAll;

  bool get _changesTerminal => terminal != (stored.terminal?.allowed ?? false);

  /// For the request, `null` when there is nothing to change or the user may not.
  bool? get newTerminal =>
      _changesTerminal && (stored.terminal?.canChange ?? false)
      ? terminal
      : null;

  static PermissionGrant _find(List<PermissionGrant> grants, String code) =>
      grants.firstWhere(
        (grant) => grant.code == code,
        orElse: () => PermissionGrant.none(code),
      );

  static PermissionPreset? _presetOf(MemberPermissions stored, Role role) =>
      stored.presets.where((preset) => preset.role == role).firstOrNull;

  PermissionGrant grant(Capability permission) =>
      _find(grants, permission.code);

  /// The most that the user may give.
  PermissionGrant most(Capability permission) =>
      _find(stored.grantable, permission.code);

  PermissionPreset? get preset => _presetOf(stored, role);

  /// Whether the permissions differ from those of the preset.
  bool get isCustomized => switch (preset) {
    final preset? => grants.any((grant) => grant != preset.grantOf(grant.code)),
    null => false,
  };

  /// The number of changed permissions. A new preset alone counts as one.
  int get changes {
    var count = 0;
    for (final (index, grant) in grants.indexed) {
      if (grant != stored.grants[index]) count++;
    }
    if (newTerminal != null) count++;
    return count == 0 && role != stored.member.role ? 1 : count;
  }
}

/// `null` until the permissions are loaded.
final editedPermissionsProvider = Provider.autoDispose
    .family<EditedPermissions?, MemberKey>(
      (ref, key) => switch (ref.watch(memberPermissionsProvider(key)).value) {
        final stored? => EditedPermissions(
          stored,
          ref.watch(permissionDraftProvider(key)),
        ),
        null => null,
      },
    );

final savePermissionsProvider = NotifierProvider.autoDispose
    .family<PermissionSaver, FormStatus, MemberKey>(PermissionSaver.new);

class PermissionSaver extends FormNotifier<EditedPermissions> {
  PermissionSaver(this._key);

  final MemberKey _key;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(EditedPermissions values) async {
    final saved = await ref
        .read(repositoriesProvider)
        .members
        .updatePermissions(
          _key.serverId,
          _key.userId,
          role: values.role,
          grants: values.grants,
          terminal: values.newTerminal,
        );
    if (!ref.mounted) return;
    ref.read(memberPermissionsProvider(_key).notifier).put(saved);
    ref.read(permissionDraftProvider(_key).notifier).clear();
    ref.read(membersProvider(_key.serverId).notifier).put(saved.member);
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
