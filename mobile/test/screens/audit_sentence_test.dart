import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/screens/labels.dart';

import '../support/api_docs.dart';
import '../support/server_http.dart';

/// What every action of docs/18 looks like. `account.*` never reaches the screen,
/// because it belongs to no server.
const _general = 'Emre, bir işlem yaptı';
const _expected =
    <String, List<(Map<String, Object?> metadata, String result, String text)>>{
      'server.created': [
        ({'name': 'Depo'}, 'success', 'Emre, sunucuyu ekledi: Depo'),
      ],
      'server.updated': [
        ({'name': 'Depo'}, 'success', 'Emre, sunucu bilgilerini güncelledi'),
      ],
      'server.deleted': [
        ({'name': 'Depo'}, 'success', 'Emre, sunucuyu sildi: Depo'),
      ],
      'agent.paired': [
        ({'name': 'Depo'}, 'success', 'Emre, ajanı eşleştirdi'),
      ],
      'agent.revoked': [
        ({'name': 'Depo'}, 'success', 'Emre, ajan anahtarını iptal etti'),
      ],
      'command.created': [
        (
          {'service_name': 'jellyfin', 'action': 'restart'},
          'success',
          'Emre, jellyfin için Yeniden başlat komutunu verdi',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'logs_tail'},
          'success',
          'Emre, jellyfin için Log komutunu verdi',
        ),
        ({'service_name': 'jellyfin', 'action': 'dance'}, 'success', _general),
      ],
      'command.finished': [
        (
          {'service_name': 'jellyfin', 'action': 'start'},
          'success',
          'Emre, jellyfin servisini başlattı',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'stop'},
          'success',
          'Emre, jellyfin servisini durdurdu',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'restart'},
          'success',
          'Emre, jellyfin servisini yeniden başlattı',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'logs_tail'},
          'success',
          'Emre, jellyfin logunu okudu',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'stop', 'status': 'failed'},
          'failed',
          'jellyfin için Durdur komutu tamamlanamadı: Başarısız',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'stop', 'status': 'rejected'},
          'failed',
          'jellyfin için Durdur komutu tamamlanamadı: Ajan reddetti',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'start', 'status': 'timeout'},
          'failed',
          'jellyfin için Başlat komutu tamamlanamadı: Zaman aşımı',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'dance', 'status': 'lost'},
          'failed',
          'jellyfin için - komutu tamamlanamadı: -',
        ),
        ({'service_name': 'jellyfin', 'action': 'dance'}, 'success', _general),
        ({'service_name': 'jellyfin', 'action': 'stop'}, 'paused', _general),
      ],
      'command.denied': [
        (
          {'service_name': 'jellyfin', 'action': 'start'},
          'denied',
          'Emre, jellyfin servisini başlatmayı denedi',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'stop'},
          'denied',
          'Emre, jellyfin servisini durdurmayı denedi',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'restart'},
          'denied',
          'Emre, jellyfin servisini yeniden başlatmayı denedi',
        ),
        (
          {'service_name': 'jellyfin', 'action': 'logs_tail'},
          'denied',
          'Emre, jellyfin logunu okumayı denedi',
        ),
        ({'service_name': 'jellyfin', 'action': 'dance'}, 'denied', _general),
      ],
      'member.joined': [
        (
          {'member_name': 'Akif', 'role': 'viewer'},
          'success',
          'Akif sunucuya katıldı (İzleyici)',
        ),
      ],
      'member.account_deleted': [
        ({'role': 'operator'}, 'success', 'Bir üye hesabını sildi (Operatör)'),
      ],
      'member.removed': [
        (
          {'member_name': 'Akif', 'role': 'viewer'},
          'success',
          'Emre, üyeyi çıkardı: Akif',
        ),
      ],
      'member.role_changed': [
        (
          {'member_name': 'Akif', 'old_role': 'operator', 'new_role': 'admin'},
          'success',
          'Emre, rol değiştirdi: Akif, Operatör → Yönetici',
        ),
      ],
      'member.permissions_changed': [
        (
          {'member_name': 'Akif', 'role': 'operator'},
          'success',
          'Emre, yetkileri değiştirdi: Akif',
        ),
      ],
      'service_permission.updated': [
        (
          {'member_name': 'Akif', 'service_name': 'jellyfin'},
          'success',
          'Emre, servis iznini değiştirdi: Akif, jellyfin',
        ),
      ],
      'invite.created': [
        (
          {'role': 'operator'},
          'success',
          'Emre, davet bağlantısı oluşturdu (Operatör)',
        ),
      ],
      'invite.revoked': [
        ({'role': 'viewer'}, 'success', 'Emre, daveti iptal etti (İzleyici)'),
      ],
      'alert_rule.created': [
        ({'metric': 'cpu'}, 'success', 'Emre, uyarı kuralı ekledi: CPU'),
        (
          {'metric': 'agent_offline'},
          'success',
          'Emre, uyarı kuralı ekledi: Ajan çevrimdışı',
        ),
      ],
      'alert_rule.updated': [
        ({'metric': 'mem'}, 'success', 'Emre, uyarı kuralını değiştirdi: RAM'),
      ],
      'alert_rule.deleted': [
        ({'metric': 'temp'}, 'success', 'Emre, uyarı kuralını sildi: Sıcaklık'),
      ],
      'alert.acknowledged': [
        ({'title': 'CPU %92'}, 'success', 'Emre, uyarıyı onayladı: CPU %92'),
      ],
      'alert.resolved': [
        ({'title': 'CPU %92'}, 'success', 'Emre, uyarıyı çözdü: CPU %92'),
      ],
      'terminal.enabled': [
        ({'name': 'Depo'}, 'success', 'Terminal sunucuda açıldı'),
      ],
      'terminal.disabled': [
        ({'name': 'Depo'}, 'success', 'Terminal sunucuda kapatıldı'),
      ],
      'terminal.opened': [
        ({'name': 'Depo'}, 'success', 'Emre, terminale bağlandı'),
      ],
      'terminal.closed': [
        (
          {'name': 'Depo', 'reason': 'idle', 'duration_s': 1500},
          'success',
          'Emre, terminal oturumunu bitirdi (25 dk)',
        ),
      ],
      'terminal.denied': [
        (
          {'name': 'Depo', 'reason': 'forbidden'},
          'denied',
          'Emre, terminal açmayı denedi: yetkisi yok',
        ),
        (
          {'name': 'Depo', 'reason': 'password'},
          'denied',
          'Emre, terminal açmayı denedi: parola hatalı',
        ),
      ],
      'account.password_changed': [(<String, Object?>{}, 'success', _general)],
      'account.password_reset': [(<String, Object?>{}, 'success', _general)],
      'account.deleted': [(<String, Object?>{}, 'success', _general)],
      'server.teleported': [
        ({'name': 'Depo'}, 'success', _general),
      ],
    };

void main() {
  AuditLog log(
    String action, {
    Map<String, Object?> metadata = const {},
    String result = 'success',
    String? actor = 'Emre',
  }) => AuditLog.fromJson(
    Json(
      auditJson(
        'l1',
        action: action,
        result: result,
        actor: actor,
        metadata: metadata,
      ),
    ),
  );

  test('every documented action is checked here', () {
    final documented = documentedAuditActions();
    expect(documented, hasLength(greaterThan(20)));
    expect(_expected.keys, containsAll(documented));
  });

  for (final MapEntry(key: action, value: cases) in _expected.entries) {
    test('the sentence of $action', () {
      for (final (metadata, result, text) in cases) {
        expect(
          auditSentence(log(action, metadata: metadata, result: result)),
          text,
        );
      }
    });

    test('$action without or with useless metadata does not fail', () {
      for (final result in ['success', 'failed', 'denied', 'paused']) {
        for (final value in <Object?>[null, 7, '', ' ', const <Object?>[]]) {
          final sentence = auditSentence(
            log(
              action,
              result: result,
              metadata: {
                for (final key in [
                  'name',
                  'service_name',
                  'member_name',
                  'title',
                  'action',
                  'status',
                  'role',
                  'old_role',
                  'new_role',
                  'metric',
                  'reason',
                  'duration_s',
                ])
                  key: ?value,
              },
            ),
          );
          expect(sentence, isNotEmpty);
          expect(sentence, isNot(contains('null')));
        }
      }
    });
  }

  test('without a user it was the system', () {
    expect(
      auditSentence(
        log('alert.resolved', actor: null, metadata: {'title': 'CPU %92'}),
      ),
      'Sistem, uyarıyı çözdü: CPU %92',
    );
    expect(
      auditSentence(log('server.teleported', actor: null)),
      'Sistem, bir işlem yaptı',
    );
  });

  test('the badges', () {
    expect(
      [for (final result in AuditResult.values) auditBadge(result).label],
      ['Başarılı', 'Reddedildi (403)', 'Başarısız', '-'],
    );
  });
}
