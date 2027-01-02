import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/customization.dart';
import '../core/theme/app_colors.dart';
import '../services/customization_store.dart';

/// `createAppContainer` supplies it, already open.
final customizationStoreProvider = Provider<CustomizationStore>(
  (_) => const CustomizationStore(null),
);

/// How the user arranged the app. A change applies at once and is stored behind it.
final customizationProvider =
    NotifierProvider<CustomizationNotifier, Customization>(
      CustomizationNotifier.new,
    );

class CustomizationNotifier extends Notifier<Customization> {
  @override
  Customization build() => ref.watch(customizationStoreProvider).read();

  void setCardLook(CardLook look) => _set(state.copyWith(cardLook: look));

  void moveSection(int from, int to) =>
      _set(state.copyWith(sections: moved(state.sections, from, to)));

  void showSection(HomeSection section, {required bool isShown}) => _set(
    state.copyWith(
      hidden: {
        for (final hidden in state.hidden)
          if (hidden != section) hidden,
        if (!isShown) section,
      },
    ),
  );

  /// [ids] are the servers of this user. Another one on the same phone keeps the order
  /// of theirs.
  void setServerOrder(List<String> ids) => _set(
    state.copyWith(
      serverOrder: [
        ...ids,
        for (final id in state.serverOrder)
          if (!ids.contains(id)) id,
      ],
    ),
  );

  /// `null` removes the look of the server.
  void setLook(String serverId, ServerLook? look) =>
      _set(state.copyWith(looks: _with(state.looks, serverId, look)));

  void setPins(String serverId, List<String> serviceIds) => _set(
    state.copyWith(
      pins: _with(state.pins, serverId, serviceIds.isEmpty ? null : serviceIds),
    ),
  );

  void setTerminalSize(TerminalSize size) =>
      _set(state.copyWith(terminalSize: size));

  void setTerminalColors(TerminalColors colors) =>
      _set(state.copyWith(terminalColors: colors));

  static Map<String, T> _with<T extends Object>(
    Map<String, T> map,
    String key,
    T? value,
  ) => {
    for (final entry in map.entries)
      if (entry.key != key) entry.key: entry.value,
    key: ?value,
  };

  void _set(Customization value) {
    state = value;
    unawaited(ref.read(customizationStoreProvider).write(value));
  }
}
