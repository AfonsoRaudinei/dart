import 'package:flutter/foundation.dart';

import '../../../core/contracts/i_producer_invite_writer.dart';

class ProducerClientLink {
  final String id;
  final String consultorUserId;
  final String clientId;
  final String? producerUserId;
  final String status;
  final DateTime expiresAt;
  final DateTime? usedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final ProducerShareSelection share;

  const ProducerClientLink({
    required this.id,
    required this.consultorUserId,
    required this.clientId,
    required this.producerUserId,
    required this.status,
    required this.expiresAt,
    required this.usedAt,
    required this.createdAt,
    required this.updatedAt,
    this.share = const ProducerShareSelection(),
  });

  factory ProducerClientLink.fromRemote(Map<String, dynamic> map) {
    return ProducerClientLink(
      id: map['id'] as String,
      consultorUserId: map['consultor_user_id'] as String,
      clientId: map['client_id'] as String,
      producerUserId: map['producer_user_id'] as String?,
      status: map['status'] as String,
      expiresAt: DateTime.parse(map['expires_at'] as String).toUtc(),
      usedAt: map['used_at'] == null
          ? null
          : DateTime.parse(map['used_at'] as String).toUtc(),
      createdAt: DateTime.parse(map['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
      share: ProducerShareSelection(
        farms: ProducerShareSelection.readFlag(map['share_farms']),
        fields: ProducerShareSelection.readFlag(map['share_fields']),
        occurrences: ProducerShareSelection.readFlag(map['share_occurrences']),
        reports: ProducerShareSelection.readFlag(map['share_reports']),
      ),
    );
  }

  factory ProducerClientLink.fromCache(Map<String, dynamic> map) {
    return ProducerClientLink(
      id: map['id'] as String,
      consultorUserId: map['consultor_user_id'] as String,
      clientId: map['client_id'] as String,
      producerUserId: map['producer_user_id'] as String?,
      status: map['status'] as String,
      expiresAt: DateTime.parse(map['expires_at'] as String).toUtc(),
      usedAt: map['used_at'] == null
          ? null
          : DateTime.parse(map['used_at'] as String).toUtc(),
      createdAt: DateTime.parse(map['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
      share: ProducerShareSelection(
        farms: ProducerShareSelection.readFlag(map['share_farms']),
        fields: ProducerShareSelection.readFlag(map['share_fields']),
        occurrences: ProducerShareSelection.readFlag(map['share_occurrences']),
        reports: ProducerShareSelection.readFlag(map['share_reports']),
      ),
    );
  }

  Map<String, dynamic> toCache({required int syncStatus}) => {
    'id': id,
    'consultor_user_id': consultorUserId,
    'client_id': clientId,
    'producer_user_id': producerUserId,
    'status': status,
    'expires_at': expiresAt.toIso8601String(),
    'used_at': usedAt?.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'sync_status': syncStatus,
    'share_farms': share.farms ? 1 : 0,
    'share_fields': share.fields ? 1 : 0,
    'share_occurrences': share.occurrences ? 1 : 0,
    'share_reports': share.reports ? 1 : 0,
  };
}

class ProducerInvite {
  final String token;
  final DateTime expiresAt;

  const ProducerInvite({required this.token, required this.expiresAt});
}

@visibleForTesting
List<String> bronzePinClientIdsOf(
  Iterable<ProducerClientLink> links,
  Set<String> consultorsWithBronzePlus,
) => [
  for (final link in links)
    if (consultorsWithBronzePlus.contains(link.consultorUserId)) link.clientId,
];

class ProducerPropertyDashboard {
  final ProducerOwnProperty ownProperty;
  final List<ProducerLinkedClient> linkedClients;

  const ProducerPropertyDashboard({
    required this.ownProperty,
    required this.linkedClients,
  });

  bool get hasLinks => linkedClients.isNotEmpty;
}

class ProducerOwnProperty {
  final String clientId;
  final String name;
  final String? email;
  final List<ProducerOwnFarm> farms;

  const ProducerOwnProperty({
    required this.clientId,
    required this.name,
    required this.email,
    required this.farms,
  });

  bool get hasFarms => farms.isNotEmpty;
}

class ProducerOwnFarm {
  final String id;
  final String name;
  final String city;
  final String state;
  final double areaHa;
  final List<ProducerOwnField> fields;

  /// Fazenda do consultor liberada pelo vínculo. O produtor vê e foca no
  /// mapa; a edição continua na conta do consultor.
  final bool sharedByConsultant;

  /// `client_id` do consultor quando [sharedByConsultant] é verdadeiro.
  final String? sourceClientId;

  const ProducerOwnFarm({
    required this.id,
    required this.name,
    required this.city,
    required this.state,
    required this.areaHa,
    required this.fields,
    this.sharedByConsultant = false,
    this.sourceClientId,
  });
}

class ProducerOwnField {
  final String id;
  final String name;
  final double areaHa;
  final bool hasGeometry;

  /// GeoJSON do contorno, quando o vínculo já trouxe a geometria.
  final String? geometryJson;

  const ProducerOwnField({
    required this.id,
    required this.name,
    required this.areaHa,
    this.hasGeometry = false,
    this.geometryJson,
  });
}

class ProducerLinkedClient {
  final ProducerClientLink link;
  final String name;
  final String? phone;
  final String? email;
  final String? city;
  final String? state;
  final List<ProducerLinkedFarm> farms;
  final List<ProducerLinkedReport> reports;
  final List<ProducerLinkedOccurrence> occurrences;

  /// Vínculo pediu ocorrências, mas o plano dos dois lados ainda não libera.
  /// Lista vazia com este flag falso: o plano ok e a linha ainda não chegou.
  final bool occurrencesHeldByPlan;

  /// CPF ou CNPJ. Só chega para outro consultor (ADR-071).
  final String? document;

  /// Nome de quem compartilhou. Só chega para outro consultor.
  /// Consultor receptor copia o cadastro (ADR-079); produtor segue a ficha
  /// reduzida.
  final String? sharedBy;

  const ProducerLinkedClient({
    required this.link,
    required this.name,
    required this.phone,
    required this.email,
    required this.city,
    required this.state,
    required this.farms,
    required this.reports,
    this.occurrences = const [],
    this.occurrencesHeldByPlan = false,
    this.document,
    this.sharedBy,
  });
}

const linkedOccurrenceCategoryLabel = <String, String>{
  'doenca': 'Doença',
  'doença': 'Doença',
  'insetos': 'Insetos',
  'pragas': 'Insetos',
  'daninhas': 'Ervas daninhas',
  'ervas_daninhas': 'Ervas daninhas',
  'nutricional': 'Nutrientes',
  'nutrientes': 'Nutrientes',
  'agua': 'Água',
  'água': 'Água',
  'amostra_solo': 'Amostra de solo',
  'plantio': 'Plantio',
  'nodulos': 'Nódulos',
  'area_visitada': 'Área visitada',
  'área visitada': 'Área visitada',
};

class ProducerLinkedOccurrence {
  final String id;
  final String title;
  final DateTime createdAt;
  final double? latitude;
  final double? longitude;
  final String? category;

  /// Urgência gravada pelo consultor (coluna `type`).
  final String? urgency;
  final String? description;

  /// Linha do servidor, só com as colunas do relatório. Os nomes são os das
  /// colunas de `occurrences`.
  final Map<String, dynamic> record;

  const ProducerLinkedOccurrence({
    required this.id,
    required this.title,
    required this.createdAt,
    this.latitude,
    this.longitude,
    this.category,
    this.urgency,
    this.description,
    this.record = const {},
  });

  bool get hasLocation {
    final lat = latitude;
    final lng = longitude;
    if (lat == null || lng == null) return false;
    if (!lat.isFinite || !lng.isFinite) return false;
    return lat != 0 || lng != 0;
  }
}

List<ProducerLinkedOccurrence> linkedOccurrenceRowsFromRemote(Object? rows) {
  return (rows as List? ?? const [])
      .map(
        (row) =>
            linkedOccurrenceFromRemote(Map<String, dynamic>.from(row as Map)),
      )
      .whereType<ProducerLinkedOccurrence>()
      .toList(growable: false);
}

/// Título legível da ocorrência do consultor, no nome do cliente vinculado.
ProducerLinkedOccurrence? linkedOccurrenceFromRemote(Map<String, dynamic> row) {
  final id = (row['id'] as String?)?.trim() ?? '';
  if (id.isEmpty || row['deleted_at'] != null) return null;
  final createdRaw = row['created_at'] as String?;
  final createdAt = createdRaw == null
      ? DateTime.now()
      : DateTime.tryParse(createdRaw)?.toLocal() ?? DateTime.now();
  return ProducerLinkedOccurrence(
    id: id,
    title: linkedOccurrenceTitle(row),
    createdAt: createdAt,
    latitude: _linkedDoubleOrNull(row['latitude'] ?? row['lat']),
    longitude: _linkedDoubleOrNull(row['longitude'] ?? row['long']),
    category: (row['category'] as String?)?.trim(),
    urgency: (row['type'] as String?)?.trim(),
    description: (row['description'] as String?)?.trim(),
    record: Map<String, dynamic>.unmodifiable(row),
  );
}

String linkedOccurrenceTitle(Map<String, dynamic> row) {
  final description = (row['description'] as String?)?.trim() ?? '';
  if (description.isNotEmpty) {
    return description.length > 80
        ? '${description.substring(0, 79)}…'
        : description;
  }
  final category = (row['category'] as String?)?.trim().toLowerCase() ?? '';
  return linkedOccurrenceCategoryLabel[category] ?? 'Ocorrência';
}

double? _linkedDoubleOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

class ProducerLinkedFarm {
  final String id;
  final String name;
  final String? city;
  final String? state;
  final double areaHa;
  final List<ProducerLinkedField> fields;

  const ProducerLinkedFarm({
    required this.id,
    required this.name,
    required this.city,
    required this.state,
    required this.areaHa,
    required this.fields,
  });
}

class ProducerLinkedField {
  final String id;
  final String name;
  final double areaHa;

  /// GeoJSON do contorno (`fields.bordadura_geo` ou desenho do vínculo).
  /// Leitura. O produtor não grava de volta na conta do consultor.
  final String? geometryJson;

  /// Desenho já baixado para o mapa. A camada de vínculo não redesenha
  /// esse contorno — quem desenha é a camada de drawings.
  final bool fromDrawing;

  const ProducerLinkedField({
    required this.id,
    required this.name,
    required this.areaHa,
    this.geometryJson,
    this.fromDrawing = false,
  });

  bool get hasGeometry {
    final raw = geometryJson?.trim() ?? '';
    return raw.isNotEmpty;
  }
}

class ProducerLinkedReport {
  final String id;
  final String title;
  final String farmName;
  final DateTime createdAt;

  /// Ids gravados em `relatorios_v2.occurrence_ids`. Vazio = relatório sem
  /// ocorrência no snapshot; a tela usa as ocorrências do vínculo.
  final List<String> occurrenceIds;

  const ProducerLinkedReport({
    required this.id,
    required this.title,
    required this.farmName,
    required this.createdAt,
    this.occurrenceIds = const [],
  });
}

/// Desenho do consultor (tabela `drawings`) para entrar no talhão da fazenda.
class ProducerLinkedDrawing {
  final String id;
  final String name;
  final double areaHa;
  final String? farmId;
  final String? groupName;
  final String? geometryJson;

  /// Quando o desenho chegou. Empate de anel fica com o mais recente.
  final DateTime? createdAt;

  const ProducerLinkedDrawing({
    required this.id,
    required this.name,
    required this.areaHa,
    this.farmId,
    this.groupName,
    this.geometryJson,
    this.createdAt,
  });
}

/// Fazendas que o produtor enxerga no card e em Minha área.
///
/// A propriedade própria vem primeiro. Fazendas do vínculo entram em seguida,
/// sem duplicar id e sem virar cadastro editável.
List<ProducerOwnFarm> producerFarmsForProducer({
  required ProducerOwnProperty own,
  required List<ProducerLinkedClient> linkedClients,
}) {
  final ownIds = own.farms.map((farm) => farm.id).toSet();
  final sharedFieldsByFarm = <String, List<ProducerLinkedField>>{};
  final linked = <ProducerOwnFarm>[];
  for (final client in linkedClients) {
    if (!client.link.share.farms && !client.link.share.fields) continue;
    for (final farm in client.farms) {
      if (farm.id.isEmpty) continue;
      if (ownIds.contains(farm.id)) {
        sharedFieldsByFarm
            .putIfAbsent(farm.id, () => <ProducerLinkedField>[])
            .addAll(farm.fields);
        continue;
      }
      ownIds.add(farm.id);
      linked.add(
        ProducerOwnFarm(
          id: farm.id,
          name: farm.name,
          city: (farm.city ?? '').trim(),
          state: (farm.state ?? '').trim(),
          areaHa: farm.areaHa,
          sharedByConsultant: true,
          sourceClientId: client.link.clientId,
          fields: farm.fields.map(_ownFieldFromLinked).toList(growable: false),
        ),
      );
    }
  }
  // Um segundo vínculo com a mesma fazenda soma talhões, venha ela da
  // propriedade própria ou de outro vínculo.
  return [...own.farms, ...linked]
      .map((farm) {
        final shared = sharedFieldsByFarm[farm.id];
        if (shared == null || shared.isEmpty) return farm;
        return ProducerOwnFarm(
          id: farm.id,
          name: farm.name,
          city: farm.city,
          state: farm.state,
          areaHa: farm.areaHa,
          sharedByConsultant: farm.sharedByConsultant,
          sourceClientId: farm.sourceClientId,
          fields: _mergeOwnFieldsWithShared(farm.fields, shared),
        );
      })
      .toList(growable: false);
}

ProducerOwnField _ownFieldFromLinked(ProducerLinkedField field) {
  return ProducerOwnField(
    id: field.id,
    name: field.name,
    areaHa: field.areaHa,
    hasGeometry: field.hasGeometry,
    geometryJson: field.geometryJson,
  );
}

/// Talhão da propriedade própria permanece. Cada talhão do vínculo entra
/// com o próprio id e o próprio contorno. O mapa único não substitui a lista.
List<ProducerOwnField> _mergeOwnFieldsWithShared(
  List<ProducerOwnField> ownFields,
  List<ProducerLinkedField> sharedFields,
) {
  final merged = [...ownFields];
  final indexById = <String, int>{
    for (var i = 0; i < merged.length; i++) merged[i].id: i,
  };
  for (final shared in sharedFields) {
    final id = shared.id.trim();
    if (id.isEmpty) continue;
    final existingIndex = indexById[id];
    if (existingIndex == null) {
      indexById[id] = merged.length;
      merged.add(_ownFieldFromLinked(shared));
      continue;
    }
    final existing = merged[existingIndex];
    if (existing.hasGeometry || !shared.hasGeometry) continue;
    merged[existingIndex] = _ownFieldFromLinked(shared);
  }
  return merged;
}

/// Encaixa desenhos do vínculo nos talhões da fazenda.
///
/// `fazenda_id` manda. Sem id, o grupo igual ao nome da fazenda manda.
/// O que sobrar sem dono vai para a única fazenda, ou para a primeira
/// quando nenhum desenho casou com fazenda nenhuma.
List<ProducerLinkedFarm> attachDrawingsToLinkedFarms({
  required List<ProducerLinkedFarm> farms,
  required List<ProducerLinkedDrawing> drawings,
}) {
  if (farms.isEmpty || drawings.isEmpty) return farms;
  final usable = drawings.where((drawing) => drawing.id.trim().isNotEmpty);
  if (usable.isEmpty) return farms;

  final assigned = <String, List<ProducerLinkedDrawing>>{
    for (final farm in farms) farm.id: <ProducerLinkedDrawing>[],
  };
  final orphans = <ProducerLinkedDrawing>[];

  for (final drawing in usable) {
    final farmId = drawing.farmId?.trim() ?? '';
    if (farmId.isNotEmpty && assigned.containsKey(farmId)) {
      assigned[farmId]!.add(drawing);
      continue;
    }
    final group = _normalizeFarmLabel(drawing.groupName ?? '');
    if (group.isNotEmpty) {
      final matches = farms
          .where((farm) => _normalizeFarmLabel(farm.name) == group)
          .toList(growable: false);
      if (matches.length == 1) {
        assigned[matches.single.id]!.add(drawing);
        continue;
      }
    }
    orphans.add(drawing);
  }

  final anyAssigned = assigned.values.any((list) => list.isNotEmpty);
  if (orphans.isNotEmpty && farms.length == 1) {
    assigned[farms.single.id]!.addAll(orphans);
  } else if (orphans.isNotEmpty && !anyAssigned) {
    assigned[farms.first.id]!.addAll(orphans);
  }

  return farms
      .map(
        (farm) => _mergeDrawingsIntoFarm(farm, assigned[farm.id] ?? const []),
      )
      .toList(growable: false);
}

ProducerLinkedFarm _mergeDrawingsIntoFarm(
  ProducerLinkedFarm farm,
  List<ProducerLinkedDrawing> drawings,
) {
  if (drawings.isEmpty) return farm;
  final byId = <String, ProducerLinkedDrawing>{
    for (final drawing in drawings) drawing.id: drawing,
  };
  final fields = <ProducerLinkedField>[];
  final seen = <String>{};

  final replacedByParts = <String>{
    for (final drawing in drawings)
      if (_sourceIdOfPart(drawing.id) case final source?) source,
  };

  for (final field in farm.fields) {
    if (replacedByParts.contains(field.id)) continue;
    seen.add(field.id);
    final drawing = byId[field.id];
    if (drawing == null || field.hasGeometry) {
      fields.add(field);
      continue;
    }
    final geometry = drawing.geometryJson?.trim() ?? '';
    if (geometry.isEmpty) {
      fields.add(field);
      continue;
    }
    fields.add(
      ProducerLinkedField(
        id: field.id,
        name: field.name,
        areaHa: field.areaHa,
        geometryJson: geometry,
        fromDrawing: true,
      ),
    );
  }

  for (final drawing in drawings) {
    if (seen.contains(drawing.id)) continue;
    seen.add(drawing.id);
    final name = drawing.name.trim();
    fields.add(
      ProducerLinkedField(
        id: drawing.id,
        name: name.isEmpty ? 'Talhão' : name,
        areaHa: drawing.areaHa,
        geometryJson: drawing.geometryJson,
        fromDrawing: true,
      ),
    );
  }

  return ProducerLinkedFarm(
    id: farm.id,
    name: farm.name,
    city: farm.city,
    state: farm.state,
    areaHa: farm.areaHa,
    fields: fields,
  );
}

String? _sourceIdOfPart(String drawingId) {
  const marker = '__parte_';
  final index = drawingId.lastIndexOf(marker);
  if (index <= 0) return null;
  final suffix = drawingId.substring(index + marker.length);
  if (int.tryParse(suffix) == null) return null;
  return drawingId.substring(0, index);
}

String _normalizeFarmLabel(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
