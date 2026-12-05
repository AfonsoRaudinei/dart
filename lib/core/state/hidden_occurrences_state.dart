import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../infra/preferences_service.dart';
import '../session/local_session_identity.dart';
import '../utils/app_logger.dart';

part 'hidden_occurrences_state.g.dart';

/// Cópia local `${remoteId}_cache_$userId` colapsa para o id remoto.
String occurrenceSourceId(String id) {
  const marker = '_cache_';
  final index = id.indexOf(marker);
  if (index <= 0) return id;
  return id.substring(0, index);
}

/// Ocorrências que a pessoa tirou do próprio mapa.
///
/// Preferência por usuário, só neste aparelho: não altera a ocorrência,
/// não sincroniza e não afeta lista, exportação ou relatórios.
@riverpod
class HiddenOccurrences extends _$HiddenOccurrences {
  static const _kKeyPrefix = 'map_hidden_occurrences_v1_';

  static String get _key =>
      '$_kKeyPrefix${LocalSessionIdentity.resolveUserId()}';

  @override
  Set<String> build() {
    try {
      final prefs = ref.read(preferencesServiceProvider);
      return {...?prefs.getStringList(_key)};
    } catch (e, st) {
      // Sem preferências, nada fica oculto: o pino continua no mapa.
      AppLogger.error(
        'leitura das ocorrências ocultas falhou',
        tag: 'HiddenOccurrences',
        error: e,
        stackTrace: st,
      );
      return const {};
    }
  }

  bool isHidden(String occurrenceId) =>
      state.contains(occurrenceSourceId(occurrenceId));

  void hide(String occurrenceId) =>
      _save({...state, occurrenceSourceId(occurrenceId)});

  void show(String occurrenceId) => showAll([occurrenceId]);

  void showAll(Iterable<String> occurrenceIds) {
    final ids = occurrenceIds.map(occurrenceSourceId).toSet();
    if (!state.any(ids.contains)) return;
    _save(state.difference(ids));
  }

  void _save(Set<String> next) {
    state = next;
    ref.read(preferencesServiceProvider).setStringList(_key, next.toList());
  }
}
