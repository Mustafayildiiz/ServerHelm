import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../providers/app_providers.dart';
import '../providers/appearance_provider.dart';
import '../providers/customization_provider.dart';
import '../providers/info_providers.dart';
import '../providers/update_provider.dart';
import '../repositories/fake/fake_backend.dart';
import '../repositories/repositories.dart';
import '../services/api_client.dart';
import '../services/app_links.dart';
import '../services/appearance_store.dart';
import '../services/customization_store.dart';
import '../services/intro_store.dart';
import '../services/secure_store.dart';
import '../services/session.dart';
import '../services/session_lock.dart';
import '../services/update_store.dart';
import 'config.dart';

/// Builds everything the app needs before its first frame, and loads the stored session
/// and the look of the app, so that the first screen is already the right one.
///
/// The optional parameters are for tests.
Future<ProviderContainer> createAppContainer(
  AppConfig config, {
  SecureStore? store,
  AssetBundle? assets,
  HttpClientAdapter? adapter,
  DateTime Function() now = DateTime.now,
  List<Override> overrides = const [],
}) async {
  final onDevice = store == null && !config.useFakeApi;
  store ??= config.useFakeApi ? MemorySecureStore() : const DeviceSecureStore();
  final session = SessionManager(
    store,
    lock: onDevice ? const DeviceSessionLock() : null,
  );
  final links = AppLinks(store);
  final (_, _, appearance, customization, updates, intro) = await (
    session.restore(),
    links.restore(),
    AppearanceStore.open(),
    CustomizationStore.open(),
    UpdateStore.open(),
    IntroStore.open(),
  ).wait;

  final Repositories Function() createRepositories;
  if (config.useFakeApi) {
    final backend = await FakeBackend.load(
      assets ?? rootBundle,
      session: session,
      now: now,
    );
    createRepositories = () => Repositories.fake(backend);
  } else {
    final client = ApiClient(
      baseUrl: config.apiBaseUrl,
      session: session,
      adapter: adapter,
    );
    createRepositories = () => Repositories.api(client);
  }

  return ProviderContainer(
    // Riverpod would repeat failed calls by itself. When to load again is defined in
    // docs/05, and most errors here do not go away.
    retry: (_, _) => null,
    overrides: [
      sessionManagerProvider.overrideWithValue(session),
      appLinksProvider.overrideWithValue(links),
      clockProvider.overrideWithValue(now),
      appearanceStoreProvider.overrideWithValue(appearance),
      customizationStoreProvider.overrideWithValue(customization),
      introStoreProvider.overrideWithValue(intro),
      supportEmailProvider.overrideWithValue(config.supportEmail),
      updateStoreProvider.overrideWithValue(updates),
      repositoryFactoryProvider.overrideWithValue(createRepositories),
      ...overrides,
    ],
  );
}
