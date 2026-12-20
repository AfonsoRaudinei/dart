import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../design/map_pin_appearance.dart';
import '../infra/preferences_service.dart';

part 'map_pin_icon_style.g.dart';

/// Estilo dos ícones de ocorrência salvo neste aparelho.
@Riverpod(keepAlive: true)
class MapPinIconStylePreference extends _$MapPinIconStylePreference {
  static const _kKey = 'map_pin_icon_style_v1';

  @override
  MapPinIconStyle build() {
    final prefs = ref.read(preferencesServiceProvider);
    return MapPinIconStyle.fromName(prefs.getString(_kKey));
  }

  void select(MapPinIconStyle style) {
    state = style;
    ref.read(preferencesServiceProvider).setString(_kKey, style.name);
  }
}
