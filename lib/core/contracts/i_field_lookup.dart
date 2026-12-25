// lib/core/contracts/i_field_lookup.dart
//
// Contrato neutro — acessível por todos os bounded contexts.
// ADR-022 (origem) + ADR-024 (expansão: geometry + listAll)
// ADR-084 (plantio, emergência e ciclo para a série de evolução)
//
// PROIBIDO: importar lib/modules/ neste arquivo.
// RETROCOMPATÍVEL: campos existentes mantidos; novos campos são nullable.

/// DTO mínimo de talhão para consumo por módulos externos.
/// NÃO é espelho completo de Talhao — apenas os campos necessários
/// para ndvi/, drawing/ e geofence (visitas/).
class FieldSummary {
  const FieldSummary({
    required this.id,
    required this.name,
    required this.farmId,
    this.areaHa,
    this.crop,
    this.harvest,
    this.bbox,
    this.geometry,
    this.clientId,
    this.dataPlantio,
    this.dataEmergencia,
    this.cicloDias,
  });

  final String id;
  final String name;
  final String farmId;
  final double? areaHa;
  final String? crop;
  final String? harvest;

  // [minLon, minLat, maxLon, maxLat]
  final List<double>? bbox;

  /// GeoJSON serializado como String (`jsonEncode` de `Map<String, dynamic>`).
  /// Nullable para retrocompatibilidade — adapters existentes podem omitir.
  /// ADR-024
  final String? geometry;

  /// Cliente dono do talhão, quando a fonte grava. O desenho pode ter cliente
  /// sem ter fazenda.
  final String? clientId;

  /// Plantio gravado no talhão (data local, sem hora). ADR-062 · ADR-084.
  final DateTime? dataPlantio;

  /// Emergência gravada no talhão (data local, sem hora). Base do DAE.
  final DateTime? dataEmergencia;

  /// Ciclo da cultivar em dias.
  final int? cicloDias;
}

/// Contrato de consulta de dados de talhão para módulos externos.
/// Implementações:
///   drawing/infra/field_lookup_adapter.dart (para ndvi/ e drawing/)
///   consultoria/fields/infra/field_lookup_geofence_adapter.dart (para visitas/)
/// ADR-022, ADR-024
abstract interface class IFieldLookup {
  Future<FieldSummary?> findById(String fieldId);
  Future<List<FieldSummary>> listByFarmId(String farmId);

  /// Retorna todos os talhões do usuário.
  /// Adicionado em ADR-024 — necessário para geofence_controller.
  Future<List<FieldSummary>> listAll();
}
