import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/repositories/repositories.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';

/// Reads assets from the disk at once. The real bundle needs real time, which a widget
/// test does not have.
class DiskAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      File(key).readAsStringSync();
}

const ownerEmail = 'sahip@serverhelm.test';
const adminEmail = 'yonetici@serverhelm.test';
const operatorEmail = 'operator@serverhelm.test';
const viewerEmail = 'izleyici@serverhelm.test';

/// Ids of the same users.
const ownerId = '10000000-0000-0000-0000-000000000001';
const adminId = '10000000-0000-0000-0000-000000000002';
const operatorId = '10000000-0000-0000-0000-000000000003';
const viewerId = '10000000-0000-0000-0000-000000000004';

/// The servers of the sample data. All four users are members of each.
const homeServer =
    '20000000-0000-0000-0000-000000000001'; // Ev Sunucusu, online
const workshopServer =
    '20000000-0000-0000-0000-000000000002'; // Atölye Mini PC, warning
const nasServer = '20000000-0000-0000-0000-000000000003'; // Atölye NAS, offline

/// Service of [homeServer].
const minecraft = '40000000-0000-0000-0000-000000000001';

/// Open alert of [workshopServer], "CPU %92".
const cpuAlert = '80000000-0000-0000-0000-000000000001';

/// Any text of 10 or more characters is a password for the fake API.
const testPassword = 'test-password';

/// The fake API with a clock that the test moves.
class FakeApi {
  FakeApi._(this.session, this._clock);

  static Future<FakeApi> start({SecureStore? store}) async {
    final clock = TestClock();
    final session = SessionManager(store ?? MemorySecureStore());
    final api = FakeApi._(session, clock);
    api.backend = await FakeBackend.load(
      DiskAssets(),
      session: session,
      now: () => clock.time,
      latency: Duration.zero,
    );
    api.repositories = Repositories.fake(api.backend);
    return api;
  }

  final SessionManager session;
  final TestClock _clock;
  late final FakeBackend backend;
  late final Repositories repositories;

  void pass(Duration time) => _clock.time = _clock.time.add(time);

  Future<void> signIn(String email) async => session.open(
    await repositories.auth.login(email: email, password: testPassword),
  );
}

class TestClock {
  DateTime time = DateTime.utc(2030, 5, 6, 7, 8, 9);
}

/// A user for tests that need a session but no data.
User testUser({String id = 'user-1', bool verified = true}) => User.fromJson(
  Json(
    jsonDecode(
      jsonEncode({
        'id': id,
        'email': '$id@serverhelm.test',
        'display_name': 'Derya Aksoy',
        'email_verified': verified,
        'created_at': '2026-01-31T14:32:00Z',
      }),
    ),
  ),
);
