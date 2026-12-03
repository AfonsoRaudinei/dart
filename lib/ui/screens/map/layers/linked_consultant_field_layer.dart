import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/agronomic_models.dart';
import 'package:soloforte_app/modules/consultoria/services/talhao_map_adapter.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/modules/produtor/data/linked_consultant_geometry.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_repository.dart';

import '../../../../core/state/map_state.dart';
import 'linked_field_mirror.dart';

/// Talhão do consultor em foco no mapa. Não entra em [selectedTalhaoIdProvider]:
/// esse id abre o talhão local e permitiria tratar a área como editável.
final linkedConsultantFocusFieldIdProvider = StateProvider<String?>(
  (ref) => null,
);

/// Contornos liberados para esta conta, produtor ou outro consultor.
/// Não usa o dashboard da propriedade própria, para não criar cadastro extra.
final linkedConsultantMapClientsProvider =
    FutureProvider.autoDispose<List<ProducerLinkedClient>>((ref) async {
      return ref
          .watch(producerLinkRepositoryProvider)
          .loadLinkedConsultantData();
    });

/// Contorno dos talhões do consultor vinculado.
///
/// Quem recebeu o vínculo, produtor ou outro consultor, ganha a cópia `vinc_`
/// no desenho e a barra usa essa cópia (ADR-071). Este polígono só aparece
/// enquanto a cópia ainda não está no controlador. A cópia não sobe no sync e
/// a linha do dono na nuvem não é alterada.
class LinkedConsultantFieldLayer extends ConsumerWidget {
  const LinkedConsultantFieldLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncClients = ref.watch(linkedConsultantMapClientsProvider);
    final clients = asyncClients.valueOrNull ?? const <ProducerLinkedClient>[];
    final settled = asyncClients.hasValue && !asyncClients.isLoading;
    final focusedId = ref.watch(linkedConsultantFocusFieldIdProvider);
    final areaUnit = ref.watch(areaDisplayUnitProvider);
    final labelPrefs = ref.watch(talhaoMapLabelPrefsProvider);
    final drawing = ref.watch(drawingControllerProvider);
    ref.listen(linkedConsultantMapClientsProvider, (previous, next) {
      final before = previous?.valueOrNull;
      final after = next.valueOrNull;
      if (before == null || after == null || next.isLoading || next.hasError) {
        return;
      }
      final staying = {for (final client in after) client.link.clientId};
      final live = ref.read(drawingControllerProvider);
      for (final client in before) {
        if (staying.contains(client.link.clientId)) continue;
        live.dropLinkedMirrorsForClient(client.link.clientId);
      }
    });
    if (clients.isEmpty) return const SizedBox.shrink();

    final mirrors = linkedMirrorFeaturesFromClients(clients);
    if (settled || mirrors.isNotEmpty) {
      final activeIds = {for (final client in clients) client.link.clientId};
      final syncingLinks = settled && !asyncClients.isLoading;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final live = ref.read(drawingControllerProvider);
        if (syncingLinks) live.syncActiveLinkedClients(activeIds);
        if (mirrors.isNotEmpty) live.adoptLinkedMirrors(mirrors);
      });
    }

    final bounds = MapCamera.maybeOf(context)?.visibleBounds;
    final polygons = <Polygon>[];

    for (final client in clients) {
      for (final farm in client.farms) {
        for (final field in farm.fields) {
          if (drawing.linkedMirrorCovers(field.id)) continue;
          polygons.addAll(
            _polygonsFor(
              field,
              isSelected: field.id == focusedId,
              unit: areaUnit,
              labelPrefs: labelPrefs,
              bounds: bounds,
            ),
          );
        }
      }
    }

    if (polygons.isEmpty) return const SizedBox.shrink();
    return PolygonLayer(polygons: polygons);
  }

  List<Polygon> _polygonsFor(
    ProducerLinkedField field, {
    required bool isSelected,
    required AreaDisplayUnit unit,
    required TalhaoMapLabelPrefs labelPrefs,
    required LatLngBounds? bounds,
  }) {
    final geometry = linkedFieldGeometryMap(field.geometryJson);
    if (geometry == null) return const [];

    final talhao = Talhao(
      id: field.id,
      name: field.name,
      areaHa: field.areaHa,
      crop: '',
      harvest: '',
      geometry: geometry,
    );
    final parts = TalhaoMapAdapter.toMapPolygons(
      talhao,
      isSelected: isSelected,
      unit: unit,
      labelPrefs: labelPrefs,
    );
    if (bounds == null) return parts;

    return parts
        .where((polygon) {
          if (polygon.points.isEmpty) return false;
          return _intersectsBounds(polygon.points, bounds);
        })
        .toList(growable: false);
  }

  static bool _intersectsBounds(List<LatLng> points, LatLngBounds bounds) {
    for (final point in points) {
      if (bounds.contains(point)) return true;
    }
    final box = LatLngBounds.fromPoints(points);
    return box.north >= bounds.south &&
        box.south <= bounds.north &&
        box.east >= bounds.west &&
        box.west <= bounds.east;
  }
}
