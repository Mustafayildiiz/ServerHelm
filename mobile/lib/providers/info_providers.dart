import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/intro_store.dart';
import '../services/outside.dart';

/// `createAppContainer` supplies it, already open.
final introStoreProvider = Provider<IntroStore>((_) => const IntroStore(null));

/// The address of the support, `null` in a build without one. `createAppContainer`
/// supplies it.
final supportEmailProvider = Provider<String?>((_) => null);

final outsideProvider = Provider((_) => const Outside());

/// The content of an asset in `assets/legal/`.
final legalTextProvider = FutureProvider.family<String, String>(
  // The provider keeps the text, a second copy is not needed.
  (_, asset) => rootBundle.loadString(asset, cache: false),
);
