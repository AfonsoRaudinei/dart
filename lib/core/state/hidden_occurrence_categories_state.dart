import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../infra/preferences_service.dart';
import '../session/local_session_identity.dart';
import '../utils/app_logger.dart';

part 'hidden_occurrence_categories_state.g.dart';

/// Chaves canônicas das categorias de ocorrência no mapa.
const kCanonicalOccurrenceCategories = <String>{
  'doenca',
  'insetos',
  'daninhas',
  'nutricional',
  'agua',
  'amostra_solo',
  'plantio',
  'nodulos',
  'area_visitada',
};

/// Converte um valor gravado para a chave canônica. Desconhecido vira null.
String? canonicalMapOccurrenceCategory(String? raw) {
  if (raw == null) return null;
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return null;
  switch (value) {
    case 'doenca':
    case 'doença':
      return 'doenca';
    case 'insetos':
    case 'pragas':
      return 'insetos';
    case 'daninhas':
    case 'ervas daninhas':
    case 'ervas_daninhas':
      return 'daninhas';
    case 'nutricional':
    case 'nutrientes':
      return 'nutricional';
    case 'agua':
    case 'água':
    case 'estresse hídrico':
      return 'agua';
    case 'amostra_solo':
    case 'amostra solo':
    case 'amostra de solo':
    case 'amostrasolo':
      return 'amostra_solo';
    case 'plantio':
      return 'plantio';
    case 'nodulos':
    case 'nódulos':
    case 'nodulacao':
    case 'nodulação':
      return 'nodulos';
    case 'area_visitada':
    case 'area visitada':
    case 'areavisitada':
    case 'área visitada':
      return 'area_visitada';
    default:
      return null;
  }
}

Set<String> _canonicalHiddenCategories(Iterable<String> raw) {
  return {for (final item in raw) ?canonicalMapOccurrenceCategory(item)};
}

/// Categorias de ocorrência que a pessoa tirou do próprio mapa.
///
/// Preferência por usuário, só neste aparelho: não altera a ocorrência,
/// não sincroniza e não afeta lista, exportação ou relatórios.
@riverpod
class HiddenOccurrenceCategories extends _$HiddenOccurrenceCategories {
  static const _kKeyPrefix = 'map_hidden_occurrence_categories_v1_';

  static String get _key =>
      '$_kKeyPrefix${LocalSessionIdentity.resolveUserId()}';

  @override
  Set<String> build() {
    try {
      final prefs = ref.read(preferencesServiceProvider);
      return _canonicalHiddenCategories(prefs.getStringList(_key) ?? const []);
    } catch (e, st) {
      // Sem preferências, nada fica oculto: as categorias continuam no mapa.
      AppLogger.error(
        'leitura das categorias ocultas falhou',
        tag: 'HiddenOccurrenceCategories',
        error: e,
        stackTrace: st,
      );
      return const {};
    }
  }

  bool isHidden(String category) {
    final key = canonicalMapOccurrenceCategory(category);
    if (key == null) return false;
    return state.contains(key);
  }

  void hide(String category) {
    final key = canonicalMapOccurrenceCategory(category);
    if (key == null || state.contains(key)) return;
    _save({...state, key});
  }

  void show(String category) {
    final key = canonicalMapOccurrenceCategory(category);
    if (key == null || !state.contains(key)) return;
    _save({...state}..remove(key));
  }

  void showAll() {
    if (state.isEmpty) return;
    _save(const {});
  }

  void _save(Set<String> next) {
    state = next;
    ref.read(preferencesServiceProvider).setStringList(_key, next.toList());
  }
}
