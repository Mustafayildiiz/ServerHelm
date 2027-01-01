import '../services/api_client.dart';
import 'account_repository.dart';
import 'alert_repository.dart';
import 'audit_repository.dart';
import 'auth_repository.dart';
import 'fake/fake_backend.dart';
import 'fake/fake_repositories.dart';
import 'fake/fake_terminal.dart';
import 'invite_repository.dart';
import 'member_repository.dart';
import 'notification_repository.dart';
import 'server_repository.dart';
import 'service_repository.dart';
import 'terminal_repository.dart';

export 'account_repository.dart';
export 'alert_repository.dart';
export 'audit_repository.dart';
export 'auth_repository.dart';
export 'invite_repository.dart';
export 'member_repository.dart';
export 'notification_repository.dart';
export 'server_repository.dart';
export 'service_repository.dart';
export 'terminal_repository.dart';

/// All repositories, either over the network or with sample data.
class Repositories {
  Repositories.api(ApiClient client)
    : auth = ApiAuthRepository(client),
      account = ApiAccountRepository(client),
      servers = ApiServerRepository(client),
      services = ApiServiceRepository(client),
      members = ApiMemberRepository(client),
      invites = ApiInviteRepository(client),
      alerts = ApiAlertRepository(client),
      notifications = ApiNotificationRepository(client),
      audit = ApiAuditRepository(client),
      terminals = ApiTerminalRepository(client);

  Repositories.fake(FakeBackend backend)
    : auth = FakeAuthRepository(backend),
      account = FakeAccountRepository(backend),
      servers = FakeServerRepository(backend),
      services = FakeServiceRepository(backend),
      members = FakeMemberRepository(backend),
      invites = FakeInviteRepository(backend),
      alerts = FakeAlertRepository(backend),
      notifications = FakeNotificationRepository(backend),
      audit = FakeAuditRepository(backend),
      terminals = FakeTerminalRepository(backend);

  final AuthRepository auth;
  final AccountRepository account;
  final ServerRepository servers;
  final ServiceRepository services;
  final MemberRepository members;
  final InviteRepository invites;
  final AlertRepository alerts;
  final NotificationRepository notifications;
  final AuditRepository audit;
  final TerminalRepository terminals;
}
