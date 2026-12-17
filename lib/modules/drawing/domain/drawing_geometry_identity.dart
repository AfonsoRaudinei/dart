import 'dart:convert';

import 'package:soloforte_app/modules/drawing/domain/drawing_utils.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

/// Chave de identidade geométrica para **novos** saves (sem [nome]).
///
/// Dois talhões ativos com mesmo cliente, tipo e contorno normalizado são
/// considerados duplicata — evita persistir de novo e tombstonar no load.
String drawingGeometryIdentityKey({
  required DrawingType tipo,
  required String? clienteId,
  required DrawingGeometry geometry,
}) {
  final normalized = DrawingUtils.normalizeGeometry(geometry);
  final clientId = clienteId?.trim() ?? '';
  return '${tipo.name}|$clientId|${jsonEncode(normalized.toJson())}';
}

String _identityKeyForFeature(DrawingFeature feature) {
  return drawingGeometryIdentityKey(
    tipo: feature.properties.tipo,
    clienteId: feature.properties.clienteId,
    geometry: feature.geometry,
  );
}

/// Primeiro talhão **ativo** em [candidates] com a mesma identidade geométrica.
DrawingFeature? findActiveFeatureWithSameGeometry({
  required Iterable<DrawingFeature> candidates,
  required DrawingType tipo,
  required String? clienteId,
  required DrawingGeometry geometry,
}) {
  final target = drawingGeometryIdentityKey(
    tipo: tipo,
    clienteId: clienteId,
    geometry: geometry,
  );
  for (final feature in candidates) {
    if (!feature.properties.ativo) continue;
    if (_identityKeyForFeature(feature) == target) {
      return feature;
    }
  }
  return null;
}