import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/map_ui_providers.dart';
import '../../../../modules/consultoria/clients/presentation/providers/field_providers.dart';
import '../../../../modules/drawing/domain/drawing_feature_actions_mode.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../../../components/map/widgets/producer_map_context_card.dart';
import '../controllers/map_viewport_controller.dart';
import '../layers/linked_consultant_field_layer.dart';
import '../layers/linked_field_mirror.dart';

/// Cópia do talhão no controlador, barra compacta e câmera no contorno.
///
/// Não abre a folha de desenho. A barra do mapa é a mesma do card.
Future<bool> selectLinkedFieldOnMap({
  required WidgetRef ref,
  required MapController mapController,
  required String fieldId,
}) async {
  final clients = await ref.read(linkedConsultantMapClientsProvider.future);
  final selection = linkedFieldSelectionFromClients(
    clients: clients,
    fieldId: fieldId,
  );
  if (selection == null) return false;

  final drawing = ref.read(drawingControllerProvider);
  await drawing.adoptLinkedMirrors([selection.feature]);
  drawing.selectFeature(
    selection.feature,
    actionsMode: DrawingFeatureActionsMode.compact,
  );
  ref.read(linkedConsultantFocusFieldIdProvider.notifier).state =
      selection.sourceId;
  ref.read(producerMapSelectedFarmIdProvider.notifier).state = selection.farmId;
  ref.read(producerMapSelectedFieldIdProvider.notifier).state =
      selection.sourceId;
  ref.read(selectedFarmIdProvider.notifier).state = selection.farmId;
  ref.read(selectedTalhaoIdProvider.notifier).state = selection.sourceId;

  final focused = MapViewportController.focusDrawingFeature(
    mapController: mapController,
    feature: selection.feature,
  );
  if (focused) {
    ref.read(viewportStateProvider.notifier).state =
        InitialViewportState.applied;
  }
  return true;
}
