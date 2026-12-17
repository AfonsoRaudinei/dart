import 'dart:convert';

import 'package:soloforte_app/modules/drawing/domain/drawing_utils.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

/// Chave para deduplicar versões com a mesma geometria no mapa.
///
/// Inclui [DrawingProperties.nome]: talhões com nomes diferentes não colapsam
/// (ex.: importação KML duplicada renomeada para Th 2).
String drawingGeometryDedupStackKey(DrawingFeature feature) {
  final geometry = DrawingUtils.normalizeGeometry(feature.geometry);
  final clientId = feature.properties.clienteId?.trim() ?? '';
  final nome = feature.properties.nome.trim().toLowerCase();
  return '${feature.properties.tipo.name}|$clientId|$nome|${jsonEncode(geometry.toJson())}';
}

String _geometryJson(DrawingGeometry geometry) {
  return jsonEncode(DrawingUtils.normalizeGeometry(geometry).toJson());
}

/// Mapeia um [fieldId] que saiu do mapa (inativo/remoto) para o talhão ativo
/// com a mesma geometria e cliente — p. ex. após dedupe ou tombstone na nuvem.
String? resolveVisibleDrawingId({
  required String fieldId,
  required List<DrawingFeature> activeFeatures,
  DrawingFeature? storedById,
}) {
  if (fieldId.isEmpty) return null;
  if (activeFeatures.any((feature) => feature.id == fieldId)) {
    return fieldId;
  }

  final reference = storedById;
  if (reference == null) return null;

  final refGeom = _geometryJson(reference.geometry);
  final refClient = reference.properties.clienteId?.trim() ?? '';
  final refTipo = reference.properties.tipo;
  final refNome = reference.properties.nome.trim().toLowerCase();

  String? findTwin({required bool requireNome}) {
    String? fallback;
    for (final feature in activeFeatures) {
      if (feature.properties.tipo != refTipo) continue;
      if ((feature.properties.clienteId?.trim() ?? '') != refClient) continue;
      if (_geometryJson(feature.geometry) != refGeom) continue;
      if (requireNome &&
          feature.properties.nome.trim().toLowerCase() != refNome) {
        continue;
      }
      if (requireNome) return feature.id;
      fallback ??= feature.id;
    }
    return fallback;
  }

  final byNome = findTwin(requireNome: true);
  if (byNome != null) return byNome;

  // Tombsone legado (dedupe antigo sem nome na chave): mesmo shape, nome novo.
  if (!reference.properties.ativo) {
    return findTwin(requireNome: false);
  }
  return null;
}