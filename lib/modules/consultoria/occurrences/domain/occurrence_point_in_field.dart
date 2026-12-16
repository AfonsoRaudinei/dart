import '../../../../core/domain/point_in_field_geometry.dart';

/// Ponto dentro do talhão. A regra mora em `core/domain`, compartilhada com o
/// Painel.
bool occurrencePointInFieldGeometry(
  String? geometryJson, {
  required double lat,
  required double lng,
}) => pointInFieldGeometry(geometryJson, lat: lat, lng: lng);
