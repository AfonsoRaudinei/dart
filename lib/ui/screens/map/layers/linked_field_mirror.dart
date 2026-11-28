import 'dart:convert';

import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';

/// Cópia local operável do desenho do consultor.
///
/// O id leva o prefixo `vinc_` para o sync não gravar por cima da linha dele.
DrawingFeature? linkedMirrorFeature({
  required String sourceId,
  required String name,
  required double areaHa,
  required String? geometryJson,
  String? farmId,
  String? clientId,
}) {
  final rawId = sourceId.trim();
  final rawGeometry = geometryJson?.trim() ?? '';
  if (rawId.isEmpty || rawGeometry.isEmpty) return null;
  try {
    final decoded = jsonDecode(rawGeometry);
    if (decoded is! Map) return null;
    final now = DateTime.now();
    final mirrorId = rawId.startsWith('vinc_') ? rawId : 'vinc_$rawId';
    return DrawingFeature(
      id: mirrorId,
      geometry: DrawingGeometry.fromJson(Map<String, dynamic>.from(decoded)),
      properties: DrawingProperties(
        nome: name.trim().isEmpty ? 'Talhão' : name.trim(),
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.gerado_sistema,
        status: DrawingStatus.aprovado,
        autorId: 'vinculo',
        autorTipo: AuthorType.consultor,
        clienteId: clientId,
        fazendaId: farmId,
        areaHa: areaHa,
        versao: 1,
        ativo: true,
        createdAt: now,
        updatedAt: now,
        syncStatus: SyncStatus.synced,
        subtipo: 'vinculo_leitura',
      ),
    );
  } catch (_) {
    return null;
  }
}

List<DrawingFeature> linkedMirrorFeaturesFromClients(
  List<ProducerLinkedClient> clients,
) {
  final features = <DrawingFeature>[];
  final seen = <String>{};
  for (final client in clients) {
    if (!client.link.share.fields) continue;
    for (final farm in client.farms) {
      for (final field in farm.fields) {
        final feature = linkedMirrorFeature(
          sourceId: field.id,
          name: field.name,
          areaHa: field.areaHa,
          geometryJson: field.geometryJson,
          farmId: farm.id,
          clientId: client.link.clientId,
        );
        if (feature == null || !seen.add(feature.id)) continue;
        features.add(feature);
      }
    }
  }
  return features;
}

class LinkedFieldMapSelection {
  const LinkedFieldMapSelection({
    required this.feature,
    required this.sourceId,
    required this.farmId,
  });

  final DrawingFeature feature;
  final String sourceId;
  final String farmId;
}

/// Talhão do vínculo que a lista pediu para abrir no mapa.
LinkedFieldMapSelection? linkedFieldSelectionFromClients({
  required List<ProducerLinkedClient> clients,
  required String fieldId,
}) {
  final wanted = fieldId.trim();
  if (wanted.isEmpty) return null;
  final sourceId = wanted.startsWith('vinc_') ? wanted.substring(5) : wanted;
  for (final client in clients) {
    if (!client.link.share.fields) continue;
    for (final farm in client.farms) {
      for (final field in farm.fields) {
        if (field.id != sourceId) continue;
        final feature = linkedMirrorFeature(
          sourceId: field.id,
          name: field.name,
          areaHa: field.areaHa,
          geometryJson: field.geometryJson,
          farmId: farm.id,
          clientId: client.link.clientId,
        );
        if (feature == null) return null;
        return LinkedFieldMapSelection(
          feature: feature,
          sourceId: field.id,
          farmId: farm.id,
        );
      }
    }
  }
  return null;
}
