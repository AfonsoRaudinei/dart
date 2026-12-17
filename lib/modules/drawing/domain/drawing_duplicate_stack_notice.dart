import 'package:soloforte_app/modules/drawing/domain/drawing_visible_field_id.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

/// Aviso quando há mais de um talhão **ativo** na mesma pilha de dedupe
/// (mesmo nome + cliente + tipo + geometria). Não persiste tombstone.
String? buildDuplicateStackNotice(Iterable<DrawingFeature> features) {
  final groups = <String, List<DrawingFeature>>{};
  for (final feature in features) {
    if (!feature.properties.ativo) continue;
    groups
        .putIfAbsent(drawingGeometryDedupStackKey(feature), () => [])
        .add(feature);
  }

  final duplicateNames = <String>[];
  for (final group in groups.values) {
    if (group.length > 1) {
      final name = group.first.properties.nome.trim();
      duplicateNames.add(name.isEmpty ? 'Sem nome' : name);
    }
  }

  if (duplicateNames.isEmpty) return null;
  if (duplicateNames.length == 1) {
    return 'Há mais de um talhão "${duplicateNames.first}" com o mesmo contorno. '
        'Abra Desenho e apague o que sobrar.';
  }
  return 'Há talhões repetidos no mapa (${duplicateNames.join(', ')}). '
      'Abra Desenho e apague o que sobrar.';
}