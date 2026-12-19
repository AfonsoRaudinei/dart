import '../../../../core/infra/preferences_service.dart';

/// Quanto tempo a mão fica na tela antes de sumir sozinha.
const Duration kMapLongPressHintDuration = Duration(seconds: 6);

/// Sem usar o toque longo por este tempo, a dica volta a aparecer.
const Duration kMapLongPressHintIdleAfter = Duration(days: 14);

/// Intervalo mínimo entre duas aparições (depois do período de aprendizado).
const Duration kMapLongPressHintCooldown = Duration(days: 7);

/// Quantas aparições "de apresentação" um usuário que nunca usou recebe,
/// uma por abertura do mapa, sem respeitar o intervalo mínimo.
const int kMapLongPressHintLearningShows = 3;

/// Decide se a mãozinha deve aparecer nesta abertura do mapa (sem efeitos).
///
/// - Nunca usou o toque longo: aparece nas primeiras [kMapLongPressHintLearningShows]
///   aberturas; depois só uma vez a cada [kMapLongPressHintCooldown].
/// - Já usou: só volta se passou [kMapLongPressHintIdleAfter] sem uso e
///   respeitando o [kMapLongPressHintCooldown] da última aparição.
bool mapLongPressHintShouldShow({
  required DateTime now,
  required DateTime? lastUsed,
  required DateTime? lastShown,
  required int shownCount,
}) {
  final cooledDown =
      lastShown == null ||
      now.difference(lastShown) >= kMapLongPressHintCooldown;

  if (lastUsed == null) {
    return shownCount < kMapLongPressHintLearningShows || cooledDown;
  }
  return now.difference(lastUsed) >= kMapLongPressHintIdleAfter && cooledDown;
}

/// Histórico persistido da dica (via [PreferencesService], único acesso a prefs).
class MapLongPressHintHistory {
  const MapLongPressHintHistory(this._prefs);

  final PreferencesService _prefs;

  static const _kLastUsed = 'map_long_press_last_used_ms_v1';
  static const _kLastShown = 'map_long_press_hint_last_shown_ms_v1';
  static const _kShownCount = 'map_long_press_hint_shown_count_v1';

  DateTime? _read(String key) {
    final ms = _prefs.getInt(key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  bool shouldShow(DateTime now) => mapLongPressHintShouldShow(
    now: now,
    lastUsed: _read(_kLastUsed),
    lastShown: _read(_kLastShown),
    shownCount: _prefs.getInt(_kShownCount) ?? 0,
  );

  Future<void> recordShown(DateTime now) async {
    await _prefs.setInt(_kLastShown, now.millisecondsSinceEpoch);
    await _prefs.setInt(_kShownCount, (_prefs.getInt(_kShownCount) ?? 0) + 1);
  }

  Future<void> recordUsed(DateTime now) =>
      _prefs.setInt(_kLastUsed, now.millisecondsSinceEpoch);
}
