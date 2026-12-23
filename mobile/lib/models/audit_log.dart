import 'account.dart';
import 'enums.dart';
import 'json.dart';

class AuditLog {
  const AuditLog({
    required this.id,
    required this.actor,
    required this.action,
    required this.result,
    required this.targetType,
    required this.targetId,
    required this.metadata,
    required this.createdAt,
  });

  factory AuditLog.fromJson(Json json) => AuditLog(
    id: json.string('id'),
    actor: json.objectOrNull('actor', UserRef.fromJson),
    action: json.string('action'),
    result: AuditResult.parse(json.string('result')),
    targetType: json.stringOrNull('target_type'),
    targetId: json.stringOrNull('target_id'),
    metadata: json.map('metadata'),
    createdAt: json.time('created_at'),
  );

  final String id;

  /// `null` when the system or the agent did it.
  final UserRef? actor;

  /// Text, because an unknown code gets a general sentence (docs/18).
  final String action;
  final AuditResult result;
  final String? targetType;
  final String? targetId;

  /// Keys per action: docs/moduller/denetim-kaydi.md.
  final Map<String, Object?> metadata;
  final DateTime createdAt;
}
