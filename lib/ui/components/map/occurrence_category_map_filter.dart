import 'dart:convert';

import '../../../core/state/hidden_occurrence_categories_state.dart';
import '../../../modules/consultoria/occurrences/domain/occurrence.dart';

/// Chave gravada no mapa para [OccurrenceCategory].
String occurrenceCategoryStorageKey(OccurrenceCategory category) {
  switch (category) {
    case OccurrenceCategory.amostraSolo:
      return 'amostra_solo';
    case OccurrenceCategory.areaVisitada:
      return 'area_visitada';
    default:
      return category.name;
  }
}

/// Categorias ativas do pino. JSON inválido cai na categoria principal.
Set<String> parseOccurrenceMapCategories({
  required String? category,
  required String? categoriasJson,
}) {
  if (categoriasJson != null && categoriasJson.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(categoriasJson);
      if (decoded is List) {
        return {
          for (final item in decoded)
            ?canonicalMapOccurrenceCategory(item?.toString()),
        };
      }
    } catch (_) {
      // JSON legado inválido: usa a categoria principal.
    }
  }
  final principal = canonicalMapOccurrenceCategory(category);
  if (principal == null) return const {};
  return {principal};
}

/// O pino some só quando todas as categorias ativas estão ocultas.
/// Sem categoria parseável, o filtro de categoria não tira o pino.
bool occurrencePinHiddenByCategories({
  required String? category,
  required String? categoriasJson,
  required Set<String> hiddenCategories,
}) {
  if (hiddenCategories.isEmpty) return false;
  final active = parseOccurrenceMapCategories(
    category: category,
    categoriasJson: categoriasJson,
  );
  if (active.isEmpty) return false;
  return active.every(hiddenCategories.contains);
}
