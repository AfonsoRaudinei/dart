import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../infra/preferences_service.dart';

part 'map_long_press_hand_enabled.g.dart';

/// Dica visual (mãozinha) de toque longo no mapa para registrar ocorrência.
@Riverpod(keepAlive: true)
class MapLongPressHandEnabled extends _$MapLongPressHandEnabled {
  static const _kKey = 'map_long_press_hand_enabled_v1';

  @override
  bool build() {
    final prefs = ref.read(preferencesServiceProvider);
    return prefs.getBool(_kKey) ?? true;
  }

  void setEnabled(bool enabled) {
    state = enabled;
    ref.read(preferencesServiceProvider).setBool(_kKey, enabled);
  }
}