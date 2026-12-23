import 'package:flutter/foundation.dart';

import 'secure_store.dart';

/// Kinds of links that open the app (docs/05, Derin bağlantılar).
enum AppLink { invite, passwordReset }

/// Keeps what came with a link until a screen uses it.
///
/// Invite codes and reset tokens are secrets. They are taken out of the link here, so
/// that no route, and nothing that prints or saves routes, ever holds one.
class AppLinks {
  AppLinks(this._store);

  static const _storageKey = 'invite_code';
  static final _inviteCode = RegExp(r'^[A-Za-z0-9-]{1,32}$');
  static final _resetToken = RegExp(r'^[A-Za-z0-9_-]{1,256}$');

  final SecureStore _store;
  final _invite = ValueNotifier<String?>(null);
  final _reset = ValueNotifier<String?>(null);
  Future<void> _storage = Future.value();

  /// Code of an invite link that was not used yet. It survives a restart, because
  /// registering and verifying an address can take a while.
  ValueListenable<String?> get inviteCode => _invite;

  /// Token of a reset link, in memory only.
  ValueListenable<String?> get resetToken => _reset;

  /// Completes when every change so far is in the storage.
  Future<void> get stored => _storage;

  /// Loads the invite code of the last start. Call it once, before the first frame.
  Future<void> restore() async {
    try {
      _invite.value = await _store.read(_storageKey);
    } on Exception {
      // The link in the message still works.
    }
  }

  /// Keeps the secret of [link]. Returns `null` when it is not a link of the app; such
  /// links are ignored.
  AppLink? open(Uri link) {
    final List<String> segments;
    try {
      segments = [
        for (final segment in link.pathSegments)
          if (segment.isNotEmpty) segment,
      ];
    } on FormatException {
      return null;
    }
    switch (segments) {
      case ['davet', final code] when _inviteCode.hasMatch(code):
        _setInvite(code);
        return AppLink.invite;
      case ['sifirla', final token] when _resetToken.hasMatch(token):
        _reset.value = token;
        return AppLink.passwordReset;
      default:
        return null;
    }
  }

  /// Call it once the invite screen has taken the code over.
  void clearInviteCode() => _setInvite(null);

  /// Call it when the token was used, or refused by the backend.
  void clearResetToken() => _reset.value = null;

  void _setInvite(String? code) {
    if (_invite.value == code) return;
    _invite.value = code;
    _storage = _storage.then((_) async {
      try {
        await (code == null
            ? _store.delete(_storageKey)
            : _store.write(_storageKey, code));
      } on Exception {
        // The code is still in memory.
      }
    });
  }
}
