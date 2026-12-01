import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/core/contracts/i_drawing_field_writer_provider.dart';
import 'package:soloforte_app/core/domain/talhao_condicao.dart';
import 'package:soloforte_app/core/geo/geo_json_polygon_geometry.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/field_providers.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/modules/map/presentation/widgets/visit_sheet.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_drawings.dart';

import 'visit_check_in_map_focus.dart';

/// Talhões da fazenda para o check-in: polígono desenhado pode receber condição.
Future<List<VisitTalhaoOption>> loadVisitTalhaoOptions(
  WidgetRef ref,
  String farmId,
) async {
  final linked = await ref.read(farmLinkedFieldsProvider(farmId).future);
  final features = ref.read(drawingControllerProvider).features;
  final corById = {
    for (final feature in features) feature.id: feature.properties.cor,
  };

  final local = [
    for (final field in linked) _optionFromLocalField(field, corById),
  ];
  if (local.isNotEmpty) return local;

  final shared = await loadSharedVisitClients(ref);
  return visitTalhaoOptionsFromSharedFarms(shared, farmId);
}

/// Cópia `vinc_` fica neste aparelho. A visita guarda o id do talhão do dono
/// e não marca condição nessa linha.
({String id, bool canRate}) visitTalhaoCheckInIdentity({
  required String fieldId,
  required bool isDrawing,
}) {
  final sourceId = linkedMirrorSourceId(fieldId);
  final mirror = sourceId != fieldId.trim();
  return (
    id: sourceId.isEmpty ? fieldId : sourceId,
    canRate: mirror ? false : isDrawing,
  );
}

VisitTalhaoOption _optionFromLocalField(
  FarmLinkedFieldSummary field,
  Map<String, int?> corById,
) {
  final identity = visitTalhaoCheckInIdentity(
    fieldId: field.id,
    isDrawing: field.isDrawing,
  );
  return VisitTalhaoOption(
    id: identity.id,
    name: field.name,
    areaHa: field.areaHa,
    canRate: identity.canRate,
    condicao: TalhaoCondicao.resolve(
      identity.canRate ? corById[field.id] : null,
    ),
    centroid: visitTalhaoCentroid(
      field.boundsVertices.isNotEmpty ? field.boundsVertices : field.vertices,
    ),
  );
}

/// Talhão só de leitura do dono. Entra para escolher e enquadrar.
/// A condição fica no desenho local desta conta (`vinc_` ou cadastro próprio).
List<VisitTalhaoOption> visitTalhaoOptionsFromSharedFarms(
  List<ProducerLinkedClient> clients,
  String farmId,
) {
  final id = farmId.trim();
  if (id.isEmpty) return const [];
  final options = <VisitTalhaoOption>[];
  for (final client in clients) {
    if (!client.link.share.fields) continue;
    for (final farm in client.farms) {
      if (farm.id != id) continue;
      for (final field in farm.fields) {
        if (field.id.trim().isEmpty) continue;
        final name = field.name.trim();
        final vertices = geoJsonVerticesForBounds(field.geometryJson);
        options.add(
          VisitTalhaoOption(
            id: field.id,
            name: name.isEmpty ? 'Talhão' : name,
            areaHa: field.areaHa,
            canRate: false,
            condicao: TalhaoCondicao.resolve(null),
            centroid: visitTalhaoCentroid(vertices),
          ),
        );
      }
    }
  }
  return options;
}

/// Grava a condição e recarrega os polígonos para o mapa mudar na hora.
Future<void> applyVisitTalhaoCondicao(
  WidgetRef ref, {
  required String fieldId,
  required TalhaoCondicao condicao,
}) async {
  await ref
      .read(iDrawingFieldWriterProvider)
      .updateFieldAvaliacao(fieldId: fieldId, condicao: condicao);
  await ref.read(drawingControllerProvider).loadFeatures();
}

LatLng? visitTalhaoCentroid(List<LatLng> points) {
  if (points.isEmpty) return null;
  var lat = 0.0;
  var lng = 0.0;
  for (final point in points) {
    lat += point.latitude;
    lng += point.longitude;
  }
  final count = points.length;
  return LatLng(lat / count, lng / count);
}
