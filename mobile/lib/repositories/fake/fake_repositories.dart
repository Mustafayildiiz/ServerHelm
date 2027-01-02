import '../../models/json.dart';
import '../../models/models.dart';
import '../../services/api_exception.dart';
import '../account_repository.dart';
import '../alert_repository.dart';
import '../audit_repository.dart';
import '../auth_repository.dart';
import '../invite_repository.dart';
import '../member_repository.dart';
import '../notification_repository.dart';
import '../server_repository.dart';
import '../service_repository.dart';
import 'fake_backend.dart';

bool _contains(Object? text, String query) =>
    text is String && text.toLowerCase().contains(query.toLowerCase());

/// Whether [time] is inside the optional limits of a filter. Like in the backend, [to]
/// itself is outside.
bool _isBetween(Object? time, DateTime? from, DateTime? to) {
  final moment = DateTime.parse(time! as String);
  return (from == null || !moment.isBefore(from)) &&
      (to == null || moment.isBefore(to));
}

class FakeAuthRepository implements AuthRepository {
  const FakeAuthRepository(this._backend);

  final FakeBackend _backend;

  AuthResponse _open(Row user) => AuthResponse(
    accessToken: 'fake-access-token',
    refreshToken: 'fake-refresh-token',
    user: User.fromJson(Json(user)),
  );

  Row? _findByEmail(String email) => _backend.users
      .where((user) => user['email'] == email.trim().toLowerCase())
      .firstOrNull;

  @override
  Future<AuthResponse> register({
    required String displayName,
    required String email,
    required String password,
  }) => _backend.call(access: FakeAccess.public, () {
    if (_findByEmail(email) != null) {
      throw _backend.error(ApiErrorCode.emailTaken);
    }
    final id = _backend.newId();
    final user = <String, Object?>{
      'id': id,
      'email': email.trim().toLowerCase(),
      'display_name': displayName.trim(),
      'email_verified': false,
      'created_at': FakeBackend.iso(_backend.now()),
    };
    _backend.users.add(user);
    _backend.notifications[id] = [];
    _backend.preferences[id] = {
      'general': _backend.defaultPreference,
      'servers': <Object?>[],
    };
    _backend.codes[id] = FakeCode(_backend.now());
    return _open(user);
  });

  @override
  Future<AuthResponse> login({
    required String email,
    required String password,
  }) => _backend.call(access: FakeAccess.public, () {
    final user = _findByEmail(email);
    if (user == null || password.length < 10) {
      throw _backend.error(ApiErrorCode.invalidCredentials);
    }
    return _open(user);
  });

  @override
  Future<void> logout({required String refreshToken, String? fcmToken}) =>
      _backend.call(access: FakeAccess.public, () {
        _backend.devices.remove(fcmToken);
      });

  @override
  Future<void> forgotPassword(String email) =>
      _backend.call(access: FakeAccess.public, () {});

  @override
  Future<void> resetPassword({
    required String token,
    required String password,
  }) => _backend.call(access: FakeAccess.public, () {
    if (token == FakeBackend.expiredResetToken ||
        !_backend.usedResetTokens.add(token)) {
      throw _backend.error(ApiErrorCode.resetLinkInvalid);
    }
  });
}

class FakeAccountRepository implements AccountRepository {
  const FakeAccountRepository(this._backend);

  static const _resendWait = Duration(seconds: 60);

  final FakeBackend _backend;

  User _user() => User.fromJson(Json(_backend.user));

  /// Sends a new code, at most one per minute.
  void _sendCode() {
    final now = _backend.now();
    final sent = _backend.codes[_backend.userId]?.sentAt;
    final wait = sent == null
        ? Duration.zero
        : _resendWait - now.difference(sent);
    if (wait > Duration.zero) {
      throw _backend.error(ApiErrorCode.rateLimited, retryAfter: wait);
    }
    _backend.codes[_backend.userId] = FakeCode(now);
  }

  void _requireUnverified() {
    if (_backend.user['email_verified'] == true) {
      throw _backend.error(ApiErrorCode.emailAlreadyVerified);
    }
  }

  @override
  Future<User> me() => _backend.call(access: FakeAccess.signedIn, _user);

  @override
  Future<User> verifyEmail(String code) =>
      _backend.call(access: FakeAccess.signedIn, () {
        if (_backend.user['email_verified'] == true) return _user();
        final sent = _backend.codes[_backend.userId];
        if (sent == null || !sent.isUsable(_backend.now())) {
          throw _backend.error(ApiErrorCode.codeExpired);
        }
        if (code != FakeBackend.verificationCode) {
          sent.attempts++;
          throw _backend.error(ApiErrorCode.codeIncorrect);
        }
        _backend.user['email_verified'] = true;
        return _user();
      });

  @override
  Future<void> resendVerification() =>
      _backend.call(access: FakeAccess.signedIn, () {
        _requireUnverified();
        _sendCode();
      });

  @override
  Future<User> changeEmail(String email) =>
      _backend.call(access: FakeAccess.signedIn, () {
        _requireUnverified();
        final address = email.trim().toLowerCase();
        if (_backend.users.any(
          (user) => user['email'] == address && user['id'] != _backend.userId,
        )) {
          throw _backend.error(ApiErrorCode.emailTaken);
        }
        _sendCode();
        _backend.user['email'] = address;
        return _user();
      });

  @override
  Future<User> updateDisplayName(String displayName) => _backend.call(() {
    _backend.user['display_name'] = displayName.trim();
    return _user();
  });

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _backend.call(() {
    if (currentPassword.length < 10) {
      throw _backend.error(
        ApiErrorCode.invalidCredentials,
        message: 'Mevcut parola hatalı.',
      );
    }
  });

  @override
  Future<void> delete(String password) =>
      _backend.call(access: FakeAccess.signedIn, () {
        if (password.length < 10) {
          throw _backend.error(
            ApiErrorCode.invalidCredentials,
            message: 'Parola hatalı.',
          );
        }
        if (_backend.members.values.any(
          (members) => members.any(
            (member) =>
                member['user_id'] == _backend.userId &&
                member['role'] == Role.owner.code,
          ),
        )) {
          throw _backend.error(ApiErrorCode.ownedServersExist);
        }
        for (final members in _backend.members.values) {
          members.removeWhere((member) => member['user_id'] == _backend.userId);
        }
        _backend.users.remove(_backend.user);
      });
}

class FakeServerRepository implements ServerRepository {
  const FakeServerRepository(this._backend);

  final FakeBackend _backend;

  /// For tests that start the whole app.
  FakeBackend get backend => _backend;

  Server _view(Row row) => Server.fromJson(Json(_backend.serverView(row)));

  @override
  Future<List<Server>> servers({String? query, ServerHealth? health}) =>
      _backend.call(
        () => [
          for (final row in _backend.servers)
            if (_backend.isMember(row['id']! as String) &&
                (query == null || _contains(row['name'], query)))
              _view(row),
        ].where((s) => health == null || s.health == health).toList(),
      );

  @override
  Future<Server> server(String id) =>
      _backend.call(() => _view(_backend.find(_backend.servers, id)));

  @override
  Future<Server> create({required String name, String? description}) =>
      _backend.call(() {
        final id = _backend.newId();
        final now = FakeBackend.iso(_backend.now());
        final row = <String, Object?>{
          'id': id,
          'name': name.trim(),
          'description': description?.trim(),
          'status': ServerStatus.pending.code,
          for (final key in [
            'last_seen_at',
            'booted_at',
            'os_info',
            'agent_version',
            'latest_metrics',
            'system',
          ])
            key: null,
          'created_at': now,
        };
        _backend.servers.insert(0, row);
        _backend.members[id] = [
          {
            'user_id': _backend.userId,
            'display_name': _backend.user['display_name'],
            'email': _backend.user['email'],
            'role': Role.owner.code,
            'joined_at': now,
          },
        ];
        return _view(row);
      });

  @override
  Future<Server> update(String id, {String? name, String? description}) =>
      _backend.call(() {
        final row = _managed(id);
        if (name != null) row['name'] = name.trim();
        if (description != null) {
          final text = description.trim();
          row['description'] = text.isEmpty ? null : text;
        }
        return _view(row);
      });

  @override
  Future<void> delete(String id) => _backend.call(() {
    _backend.servers.remove(_managed(id));
    for (final rows in [
      _backend.services,
      _backend.commands,
      _backend.alerts,
      _backend.alertRules,
    ]) {
      rows.removeWhere((row) => row['server_id'] == id);
    }
    _backend.members.remove(id);
    _backend.invites.removeWhere((invite) => invite.serverId == id);
  });

  @override
  Future<Server> pair(String id, String code) => _backend.call(() {
    final row = _managed(id);
    if (_backend.isPaired(row)) {
      throw _backend.error(ApiErrorCode.serverAlreadyPaired);
    }
    if (normalizeFakeCode(code) != normalizeFakeCode(FakeBackend.pairingCode)) {
      throw _backend.error(ApiErrorCode.pairingCodeInvalid);
    }
    _backend.agentPaired(id);
    return _view(row);
  });

  @override
  Future<Server> revokeAgent(String id) => _backend.call(() {
    final row = _managed(id);
    _backend.agentRevoked(row);
    return _view(row);
  });

  @override
  Future<Metrics> metrics(String id, MetricsRange range) => _backend.call(() {
    final server = _backend.find(_backend.servers, id);
    _backend.require(id, 'server.view');
    final (seconds, count) = switch (range) {
      MetricsRange.hour => (30, 120),
      MetricsRange.day => (300, 288),
      MetricsRange.week => (3600, 168),
    };
    final pattern = (_backend.metrics['points']! as List<Object?>).cast<Row>();
    final bucket = Duration(seconds: seconds);
    // The points end where the server was last seen.
    final last = server['status'] == ServerStatus.online.code
        ? _backend.now()
        : DateTime.tryParse(server['last_seen_at'] as String? ?? '');
    return Metrics.fromJson(
      Json({
        'range': range.code,
        'bucket_seconds': seconds,
        'points': [
          if (last != null)
            for (var i = 0; i < count; i++)
              // A gap, so that the chart shows a cut line.
              if (i < count ~/ 2 || i > count ~/ 2 + 4)
                {
                  ...pattern[i % pattern.length],
                  'ts': FakeBackend.iso(last.subtract(bucket * (count - i))),
                },
        ],
      }),
    );
  });

  @override
  Future<Report> report(String id, {required int days}) => _backend.call(() {
    _backend.require(id, 'report.view');
    final sample = _backend.report;
    // Without an agent nothing was ever measured.
    final isNew = _backend.find(_backend.servers, id)['last_seen_at'] == null;
    final counts = [
      for (final day
          in (sample['daily_commands']! as List<Object?>).cast<Row>())
        day['count']! as int,
    ];
    final now = _backend.now();
    final daily = [
      for (var i = days - 1; i >= 0; i--)
        {
          'date': FakeBackend.iso(
            DateTime.utc(now.year, now.month, now.day - i),
          ).substring(0, 10),
          'count': isNew ? 0 : counts[(days - 1 - i) % counts.length],
        },
    ];
    final total = daily.fold(0, (sum, day) => sum + (day['count']! as int));
    final failed = total ~/ 20;
    return Report.fromJson(
      Json({
        ...sample,
        'days': days,
        'from': FakeBackend.iso(now.subtract(Duration(days: days))),
        'to': FakeBackend.iso(now),
        'commands': {
          ...(sample['commands']! as Row),
          'total': total,
          'succeeded': total - failed,
          'failed': failed,
          if (isNew) 'denied': 0,
        },
        if (isNew) ...{
          'uptime_pct': null,
          'offline_seconds': 0,
          'alerts': {'opened': 0, 'resolved': 0},
        },
        'daily_commands': daily,
      }),
    );
  });

  Row _managed(String id) {
    final row = _backend.find(_backend.servers, id);
    _backend.require(id, 'server.manage');
    return row;
  }
}

class FakeServiceRepository implements ServiceRepository {
  const FakeServiceRepository(this._backend);

  final FakeBackend _backend;

  Service _view(Row row) => Service.fromJson(Json(_backend.serviceView(row)));
  Command _viewCommand(Row row) =>
      Command.fromJson(Json(_backend.commandView(row)));

  Row _find(String id) {
    final row = _backend.find(_backend.services, id);
    _backend.require(row['server_id']! as String, 'service.view');
    return row;
  }

  bool _mayRead(Row command) {
    final serverId = command['server_id']! as String;
    if (!_backend.isMember(serverId)) return false;
    return (command['requested_by']! as Row)['id'] == _backend.userId ||
        _backend.capabilitiesIn(serverId).contains('command.history');
  }

  /// Returns the command an earlier call with the same key has made, or a new one.
  Command _create(
    Row service,
    CommandAction action,
    Row args,
    String idempotencyKey,
  ) {
    final key = (_backend.userId, idempotencyKey);
    final request = '${service['id']} ${action.code} $args';
    final earlier = _backend.idempotencyKeys[key];
    if (earlier != null) {
      if (earlier.request != request) {
        throw _backend.error(ApiErrorCode.idempotencyConflict);
      }
      return _viewCommand(earlier.command);
    }
    if (service['status'] == ServiceStatus.missing.code) {
      throw _backend.error(ApiErrorCode.serviceMissing);
    }
    if (action != CommandAction.logsTail &&
        _backend.activeCommand(service) != null) {
      throw _backend.error(ApiErrorCode.commandInProgress);
    }
    final command = _backend.addCommand(service, action, args);
    _backend.idempotencyKeys[key] = (request: request, command: command);
    return _viewCommand(command);
  }

  @override
  Future<List<Service>> services(
    String serverId, {
    String? query,
    ServiceStatus? status,
    ServiceKind? kind,
  }) => _backend.call(() {
    _backend.require(serverId, 'service.view');
    return [
      for (final row in _backend.services)
        if (row['server_id'] == serverId &&
            (query == null || _contains(row['name'], query)) &&
            (status == null || row['status'] == status.code) &&
            (kind == null || row['kind'] == kind.code))
          _view(row),
    ];
  });

  @override
  Future<Service> service(String id) => _backend.call(() => _view(_find(id)));

  @override
  Future<Command> run(
    String serviceId,
    CommandAction action, {
    required String idempotencyKey,
  }) => _backend.call(() {
    final service = _find(serviceId);
    _backend.requireForService(service, 'service.${action.code}');
    return _create(service, action, const {}, idempotencyKey);
  });

  @override
  Future<Command> requestLogs(
    String serviceId, {
    int lines = 200,
    required String idempotencyKey,
  }) => _backend.call(() {
    final service = _find(serviceId);
    _backend.requireForService(service, 'logs.read');
    return _create(service, CommandAction.logsTail, {
      'lines': lines,
    }, idempotencyKey);
  });

  @override
  Future<Command> command(String id) => _backend.call(() {
    final row = _backend.find(_backend.commands, id);
    if (!_mayRead(row)) throw _backend.error(ApiErrorCode.notFound);
    return _viewCommand(row);
  });

  @override
  Future<Paged<Command>> commands(
    String serverId, {
    String? serviceId,
    Set<CommandStatus> statuses = const {},
    DateTime? from,
    DateTime? to,
    String? cursor,
    int? limit,
  }) => _backend.call(() {
    _backend.require(serverId, 'server.view');
    final rows = [
      for (final row in _backend.commands)
        if (row['server_id'] == serverId &&
            _mayRead(row) &&
            (serviceId == null || row['service_id'] == serviceId) &&
            (statuses.isEmpty ||
                statuses.any((status) => status.code == row['status'])) &&
            _isBetween(row['created_at'], from, to))
          _backend.commandView(row),
    ];
    return Paged.fromJson(
      Json(_backend.page(rows, cursor, limit)),
      Command.fromJson,
    );
  });
}

class FakeMemberRepository implements MemberRepository {
  const FakeMemberRepository(this._backend);

  final FakeBackend _backend;

  Member _view(String serverId, Row row) =>
      Member.fromJson(Json(_backend.memberView(serverId, row)));

  Row _find(String serverId, String userId) {
    _backend.require(serverId, 'member.manage');
    return _backend.memberOf(serverId, userId) ??
        (throw _backend.error(ApiErrorCode.notFound));
  }

  Row _findEditable(String serverId, String userId) {
    final row = _find(serverId, userId);
    if (row['role'] == Role.owner.code) {
      throw _backend.error(ApiErrorCode.ownerProtected);
    }
    if (!_backend.canEdit(serverId, row)) {
      throw _backend.error(ApiErrorCode.roleCeiling);
    }
    return row;
  }

  MemberPermissions _permissions(String serverId, Row row) {
    final view = _view(serverId, row);
    return MemberPermissions(
      member: view,
      grants: _backend.grantsOf(serverId, row),
      grantable: [
        for (final grant in _backend.grantableIn(serverId))
          view.canEdit ? grant : PermissionGrant.none(grant.code),
      ],
      presets: [
        for (final preset in _backend.memberPermissions.presets)
          PermissionPreset(
            role: preset.role,
            assignable: _backend.mayAssign(serverId, preset),
            permissions: preset.permissions,
          ),
      ],
      services: [
        for (final service in _backend.services)
          if (service['server_id'] == serverId)
            PermissionService(
              id: service['id']! as String,
              name: service['name']! as String,
            ),
      ]..sort((a, b) => a.name.compareTo(b.name)),
      terminal: TerminalGrant(
        allowed: _backend.mayOpenTerminal(serverId, view.userId),
        canChange: _backend.roleIn(serverId) == Role.owner.code,
      ),
    );
  }

  /// Invites end with the right to create them (docs/06).
  void _revokeInvitesOf(String serverId, String userId) {
    for (final invite in _backend.invites) {
      if (invite.serverId == serverId &&
          (invite.row['created_by']! as Row)['id'] == userId) {
        invite.revoked = true;
      }
    }
  }

  @override
  Future<List<Member>> members(String serverId) => _backend.call(() {
    _backend.require(serverId, 'member.manage');
    return [
      for (final row in _backend.members[serverId]!) _view(serverId, row),
    ];
  });

  @override
  Future<void> remove(String serverId, String userId) => _backend.call(() {
    _backend.members[serverId]!.remove(_findEditable(serverId, userId));
    _backend.grants.remove((serverId, userId));
    _backend.terminalMembers.remove((serverId, userId));
    _revokeInvitesOf(serverId, userId);
  });

  @override
  Future<MemberPermissions> permissions(String serverId, String userId) =>
      _backend.call(() {
        final row = _find(serverId, userId);
        if (row['role'] == Role.owner.code) {
          throw _backend.error(ApiErrorCode.ownerProtected);
        }
        return _permissions(serverId, row);
      });

  @override
  Future<MemberPermissions> updatePermissions(
    String serverId,
    String userId, {
    required Role role,
    required List<PermissionGrant> grants,
    bool? terminal,
  }) => _backend.call(() {
    final row = _findEditable(serverId, userId);
    if (row['role'] != role.code &&
        !_backend.assignableRoles(serverId).contains(role.code)) {
      throw _backend.error(ApiErrorCode.roleCeiling);
    }
    if (!FakeBackend.isWithin(grants, _backend.grantableIn(serverId))) {
      throw _backend.error(ApiErrorCode.permissionCeiling);
    }
    final manages = grants.any(
      (grant) => grant.code == Capability.memberManage.code && grant.isAll,
    );
    final key = (serverId, userId);
    if (terminal ?? false) {
      if (_backend.roleIn(serverId) != Role.owner.code) {
        throw _backend.error(ApiErrorCode.permissionCeiling);
      }
      if (!manages) throw _backend.error(ApiErrorCode.validationFailed);
      _backend.terminalMembers.add(key);
    } else if (terminal == false || !manages || row['role'] != role.code) {
      _backend.terminalMembers.remove(key);
    }
    row['role'] = role.code;
    _backend.grants[key] = grants;
    if (!manages) _revokeInvitesOf(serverId, userId);
    return _permissions(serverId, row);
  });
}

class FakeInviteRepository implements InviteRepository {
  const FakeInviteRepository(this._backend);

  final FakeBackend _backend;

  FakeInvite _findByCode(String code) {
    final invite = _backend.invites
        .where(
          (invite) => normalizeFakeCode(invite.code) == normalizeFakeCode(code),
        )
        .firstOrNull;
    if (invite == null) throw _backend.error(ApiErrorCode.inviteNotFound);
    if (invite.revoked) throw _backend.error(ApiErrorCode.inviteRevoked);
    if (invite.isExpired(_backend.now())) {
      throw _backend.error(ApiErrorCode.inviteExpired);
    }
    if (invite.isExhausted) throw _backend.error(ApiErrorCode.inviteExhausted);
    return invite;
  }

  @override
  Future<List<Invite>> invites(String serverId) => _backend.call(() {
    _backend.require(serverId, 'member.manage');
    return [
      for (final invite in _backend.invites)
        if (invite.serverId == serverId && invite.isUsable(_backend.now()))
          Invite.fromJson(Json(invite.row)),
    ];
  });

  @override
  Future<CreatedInvite> create(
    String serverId, {
    required Role role,
    required int expiresInDays,
    required int maxUses,
  }) => _backend.call(() {
    _backend.require(serverId, 'member.manage');
    if (!_backend.assignableRoles(serverId).contains(role.code)) {
      throw _backend.error(ApiErrorCode.roleCeiling);
    }
    final now = _backend.now();
    final code = _backend.newInviteCode();
    final row = <String, Object?>{
      'id': _backend.newId(),
      'role': role.code,
      'expires_at': FakeBackend.iso(now.add(Duration(days: expiresInDays))),
      'max_uses': maxUses,
      'used_count': 0,
      'created_by': _backend.userRef,
      'created_at': FakeBackend.iso(now),
    };
    _backend.invites.insert(0, FakeInvite(serverId, code, row));
    return CreatedInvite.fromJson(
      Json({
        ...row,
        'code': code,
        'url': 'https://serverhelm.invalid/davet/$code',
      }),
    );
  });

  @override
  Future<void> revoke(String serverId, String inviteId) => _backend.call(() {
    _backend.require(serverId, 'member.manage');
    final invite = _backend.invites
        .where(
          (invite) =>
              invite.serverId == serverId && invite.row['id'] == inviteId,
        )
        .firstOrNull;
    if (invite == null) throw _backend.error(ApiErrorCode.notFound);
    invite.revoked = true;
  });

  @override
  Future<InvitePreview> preview(String code) => _backend.call(() {
    final invite = _findByCode(code);
    return InvitePreview.fromJson(
      Json({
        'server_name': _backend.find(_backend.servers, invite.serverId)['name'],
        'role': invite.row['role'],
        'invited_by': invite.row['created_by'],
        'expires_at': invite.row['expires_at'],
        'already_member': _backend.isMember(invite.serverId),
      }),
    );
  });

  @override
  Future<Server> accept(String code) => _backend.call(() {
    final invite = _findByCode(code);
    final serverId = invite.serverId;
    if (_backend.isMember(serverId)) {
      throw _backend.error(ApiErrorCode.alreadyMember);
    }
    invite.row['used_count'] = (invite.row['used_count']! as int) + 1;
    _backend.members[serverId]!.add({
      'user_id': _backend.userId,
      'display_name': _backend.user['display_name'],
      'email': _backend.user['email'],
      'role': invite.row['role'],
      'joined_at': FakeBackend.iso(_backend.now()),
    });
    return Server.fromJson(
      Json(_backend.serverView(_backend.find(_backend.servers, serverId))),
    );
  });
}

class FakeAlertRepository implements AlertRepository {
  const FakeAlertRepository(this._backend);

  final FakeBackend _backend;

  Alert _view(Row row) => Alert.fromJson(Json(_backend.alertView(row)));

  Row _findActive(String id) {
    final row = _backend.find(_backend.alerts, id);
    _backend.require(row['server_id']! as String, 'alert.ack');
    if (row['status'] == AlertStatus.resolved.code) {
      throw _backend.error(ApiErrorCode.alertAlreadyResolved);
    }
    return row;
  }

  Row _findRule(String id) {
    final row = _backend.find(_backend.alertRules, id);
    _backend.require(row['server_id']! as String, 'alert.manage');
    return row;
  }

  @override
  Future<Paged<Alert>> alerts({
    Set<AlertStatus> statuses = const {},
    String? serverId,
    String? cursor,
    int? limit,
  }) => _backend.call(() {
    final rows = [
      for (final row in _backend.alerts)
        if (_backend.isMember(row['server_id']! as String) &&
            (serverId == null || row['server_id'] == serverId) &&
            (statuses.isEmpty ||
                statuses.any((status) => status.code == row['status'])))
          _backend.alertView(row),
    ];
    return Paged.fromJson(
      Json(_backend.page(rows, cursor, limit)),
      Alert.fromJson,
    );
  });

  @override
  Future<Alert> alert(String id) =>
      _backend.call(() => _view(_backend.find(_backend.alerts, id)));

  @override
  Future<Alert> acknowledge(String id) => _backend.call(() {
    final row = _findActive(id);
    if (row['status'] == AlertStatus.open.code) {
      row.addAll({
        'status': AlertStatus.acknowledged.code,
        'acknowledged_by': _backend.userRef,
        'acknowledged_at': FakeBackend.iso(_backend.now()),
      });
    }
    return _view(row);
  });

  @override
  Future<Alert> resolve(String id) => _backend.call(() {
    final row = _findActive(id)
      ..addAll({
        'status': AlertStatus.resolved.code,
        'resolved_by': _backend.userRef,
        'resolved_at': FakeBackend.iso(_backend.now()),
      });
    return _view(row);
  });

  @override
  Future<List<AlertRule>> rules(String serverId) => _backend.call(() {
    _backend.require(serverId, 'alert.manage');
    return [
      for (final row in _backend.alertRules)
        if (row['server_id'] == serverId) AlertRule.fromJson(Json(row)),
    ];
  });

  @override
  Future<AlertRule> createRule(String serverId, NewAlertRule rule) =>
      _backend.call(() {
        _backend.require(serverId, 'alert.manage');
        final row = {
          'id': _backend.newId(),
          'server_id': serverId,
          ...rule.toJson(),
        };
        _backend.alertRules.add(row);
        return AlertRule.fromJson(Json(row));
      });

  @override
  Future<AlertRule> updateRule(String id, AlertRuleChanges changes) =>
      _backend.call(() {
        final row = _findRule(id)..addAll(changes.toJson());
        return AlertRule.fromJson(Json(row));
      });

  @override
  Future<void> deleteRule(String id) => _backend.call(() {
    _backend.alertRules.remove(_findRule(id));
    for (final alert in _backend.alerts) {
      if (alert['rule_id'] != id) continue;
      alert['rule_id'] = null;
      if (alert['status'] == AlertStatus.resolved.code) continue;
      alert['status'] = AlertStatus.resolved.code;
      alert['resolved_at'] = FakeBackend.iso(_backend.now());
    }
  });
}

class FakeNotificationRepository implements NotificationRepository {
  const FakeNotificationRepository(this._backend);

  final FakeBackend _backend;

  List<Row> get _rows => _backend.notifications[_backend.userId]!;
  Row get _preferences => _backend.preferences[_backend.userId]!;
  List<Object?> get _servers => _preferences['servers']! as List<Object?>;

  void _read(Row row) => row['read_at'] ??= FakeBackend.iso(_backend.now());

  @override
  Future<NotificationPage> notifications({String? cursor, int? limit}) =>
      _backend.call(
        () => NotificationPage.fromJson(
          Json({
            ..._backend.page(_rows, cursor, limit),
            'unread_count': _rows.where((row) => row['read_at'] == null).length,
          }),
        ),
      );

  @override
  Future<void> markRead(String id) =>
      _backend.call(() => _read(_backend.find(_rows, id)));

  @override
  Future<void> markAllRead() => _backend.call(() => _rows.forEach(_read));

  @override
  Future<NotificationPreferences> preferences() =>
      _backend.call(() => NotificationPreferences.fromJson(Json(_preferences)));

  @override
  Future<NotificationPreference> updateGeneralPreference(
    NotificationPreference preference,
  ) => _backend.call(() {
    _preferences['general'] = preference.toJson();
    return preference;
  });

  @override
  Future<NotificationPreference> updateServerPreference(
    String serverId,
    NotificationPreference preference,
  ) => _backend.call(() {
    _backend.require(serverId, 'server.view');
    _removeServer(serverId);
    _servers.add({
      'server_id': serverId,
      'server_name': _backend.find(_backend.servers, serverId)['name'],
      ...preference.toJson(),
    });
    return preference;
  });

  @override
  Future<void> deleteServerPreference(String serverId) =>
      _backend.call(() => _removeServer(serverId));

  void _removeServer(String serverId) =>
      _servers.removeWhere((row) => (row! as Row)['server_id'] == serverId);

  @override
  Future<void> registerDevice(String fcmToken) => _backend.call(() {
    _backend.devices[fcmToken] = _backend.userId;
  });
}

/// Shows the sample log of the first server. Actions in the app do not add to it.
class FakeAuditRepository implements AuditRepository {
  const FakeAuditRepository(this._backend);

  static const _names = ['name', 'service_name', 'member_name', 'title'];

  final FakeBackend _backend;

  bool _matches(Row row, String query) =>
      _contains((row['actor'] as Row?)?['display_name'], query) ||
      _names.any((key) => _contains((row['metadata']! as Row)[key], query));

  @override
  Future<Paged<AuditLog>> logs(
    String serverId, {
    String? query,
    AuditResult? result,
    String? action,
    String? userId,
    DateTime? from,
    DateTime? to,
    String? cursor,
    int? limit,
  }) => _backend.call(() {
    _backend.require(serverId, 'audit.read');
    final rows = [
      if (serverId == _backend.auditedServerId)
        for (final row in _backend.auditLogs)
          if ((query == null || _matches(row, query)) &&
              (result == null || row['result'] == result.code) &&
              (action == null || row['action'] == action) &&
              (userId == null || (row['actor'] as Row?)?['id'] == userId) &&
              _isBetween(row['created_at'], from, to))
            row,
    ];
    return Paged.fromJson(
      Json(_backend.page(rows, cursor, limit)),
      AuditLog.fromJson,
    );
  });
}
