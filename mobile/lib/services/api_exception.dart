import '../core/strings.dart';

/// `error.code` of docs/11. Decisions are made with this, never with the HTTP status:
/// a proxy in front of the backend can answer with any status.
enum ApiErrorCode {
  badRequest('bad_request'),

  unauthorized('unauthorized'),
  tokenExpired('token_expired'),
  invalidCredentials('invalid_credentials'),
  refreshInvalid('refresh_invalid'),
  accountDisabled('account_disabled'),
  agentRevoked('agent_revoked'),

  forbidden('forbidden'),
  emailNotVerified('email_not_verified'),
  roleCeiling('role_ceiling'),
  permissionCeiling('permission_ceiling'),

  notFound('not_found'),
  pairingCodeInvalid('pairing_code_invalid'),
  inviteNotFound('invite_not_found'),

  emailTaken('email_taken'),
  emailAlreadyVerified('email_already_verified'),
  serverAlreadyPaired('server_already_paired'),
  alreadyMember('already_member'),
  ownerProtected('owner_protected'),
  notOperator('not_operator'),
  commandInProgress('command_in_progress'),
  serviceMissing('service_missing'),
  idempotencyConflict('idempotency_conflict'),
  commandFinished('command_finished'),
  alertAlreadyResolved('alert_already_resolved'),
  terminalDisabled('terminal_disabled'),
  terminalOffline('terminal_offline'),
  terminalLimit('terminal_limit'),
  ownedServersExist('owned_servers_exist'),

  codeExpired('code_expired'),
  resetLinkInvalid('reset_link_invalid'),
  inviteExpired('invite_expired'),
  inviteRevoked('invite_revoked'),
  inviteExhausted('invite_exhausted'),

  validationFailed('validation_failed'),
  codeIncorrect('code_incorrect'),

  rateLimited('rate_limited'),

  /// Also used for an answer that cannot be read.
  internal('internal'),

  /// Made by the app: no connection, or no answer in time.
  network('network'),

  /// A code this version does not know. The message still comes from the backend.
  unknown('unknown');

  const ApiErrorCode(this.code);

  factory ApiErrorCode.parse(String code) => values.firstWhere(
    (value) => value.code == code && value != network,
    orElse: () => unknown,
  );

  final String code;
}

/// Failure of an API call.
///
/// It is the only error that leaves the network layer. It never carries the request,
/// whose header and body may hold a token, a code or a password.
class ApiException implements Exception {
  const ApiException(
    this.code,
    this.message, {
    this.statusCode,
    this.fields = const {},
    this.retryAfter,
    this.requestId,
  });

  const ApiException.network()
    : this(ApiErrorCode.network, Strings.errorNetwork);

  /// The answer could not be read.
  const ApiException.unreadable({int? statusCode})
    : this(
        ApiErrorCode.internal,
        Strings.errorInternal,
        statusCode: statusCode,
      );

  final ApiErrorCode code;

  /// Turkish text that may be shown to the user.
  final String message;
  final int? statusCode;

  /// Messages per form field, only for [ApiErrorCode.validationFailed].
  final Map<String, String> fields;

  /// How long to wait before the next try, for [ApiErrorCode.rateLimited].
  final Duration? retryAfter;

  /// Finds the request in the backend log.
  final String? requestId;

  @override
  String toString() =>
      'ApiException(${code.code}, status: $statusCode, request: $requestId)';
}
