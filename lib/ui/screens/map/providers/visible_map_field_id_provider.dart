import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/contracts/i_drawing_visible_field_resolver_provider.dart';
import '../../../../modules/drawing/domain/models/drawing_models.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';

/// Recorte das features ativas que [resolveVisibleDrawingId] consulta.
///
/// `DrawingController.features` devolve lista nova a cada leitura, então o
/// select compara este texto — lista mutada in-place ou identidade da lista
/// quebraria o recorte.
String visibleMapFieldFeaturesSelectKey(DrawingController controller) {
  final buf = StringBuffer();
  for (final DrawingFeature feature in controller.features) {
    buf
      ..write(feature.id)
      ..write('|')
      ..write(feature.properties.tipo.name)
      ..write('|')
      ..write(feature.properties.clienteId ?? '')
      ..write('|')
      ..write(feature.properties.nome)
      ..write('|')
      ..write(jsonEncode(feature.geometry.toJson()))
      ..write(';');
  }
  return buf.toString();
}

/// Id de talhão visível no mapa (NDVI, vértices), via [IDrawingVisibleFieldResolver].
final visibleMapFieldIdProvider = FutureProvider.family<String?, String>((
  ref,
  rawFieldId,
) {
  if (rawFieldId.isEmpty) return Future.value(null);

  final idIsActive = ref.watch(
    drawingControllerProvider.select(
      (controller) =>
          controller.features.any((feature) => feature.id == rawFieldId),
    ),
  );
  if (idIsActive) {
    // Id ativo: o recorte das features basta; notify irrelevante não resolve.
    ref.watch(
      drawingControllerProvider.select(visibleMapFieldFeaturesSelectKey),
    );
  } else {
    // Id fora das ativas: o resolver lê o registro inativo no repositório.
    // O select só das ativas não muda quando [loadFeatures] materializa o
    // tombstone, então observa o controller sem recorte.
    ref.watch(drawingControllerProvider);
  }

  return ref
      .read(drawingVisibleFieldResolverProvider)
      .resolveVisibleFieldId(rawFieldId)
      .then((resolved) => resolved ?? rawFieldId);
});
