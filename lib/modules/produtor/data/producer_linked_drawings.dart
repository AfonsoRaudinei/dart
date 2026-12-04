import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/geodesic_utils.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/session/local_session_identity.dart';
import 'linked_consultant_geometry.dart';
import 'producer_link_models.dart';

/// Lê desenhos do consultor e encaixa nos talhões da fazenda vinculada.
class ProducerLinkedDrawingLoader {
  ProducerLinkedDrawingLoader(this._client);

  final SupabaseClient _client;

  Future<ProducerLinkedClient> attach(ProducerLinkedClient client) async {
    if (!client.link.share.fields || client.farms.isEmpty) return client;
    try {
      final farmIds = client.farms
          .map((farm) => farm.id)
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      var drawings = await _loadLocal(client.link.clientId, farmIds);
      if (drawings.isEmpty) {
        drawings = await _loadRemote(client.link.clientId);
      }
      if (drawings.isEmpty) return client;
      final hidden = await _hiddenMirrorSourceIds();
      if (hidden.isNotEmpty) {
        drawings = [
          for (final drawing in drawings)
            if (!hidden.contains(linkedMirrorSourceId(drawing.id))) drawing,
        ];
      }
      return ProducerLinkedClient(
        link: client.link,
        name: client.name,
        phone: client.phone,
        email: client.email,
        city: client.city,
        state: client.state,
        farms: attachDrawingsToLinkedFarms(
          farms: client.farms,
          drawings: dedupeLinkedDrawingsByRing(
            drawingsKeepingEachPart(drawings),
          ),
        ),
        reports: client.reports,
        occurrences: client.occurrences,
        occurrencesHeldByPlan: client.occurrencesHeldByPlan,
        document: client.document,
        sharedBy: client.sharedBy,
      );
    } catch (_) {
      return client;
    }
  }

  Future<List<ProducerLinkedDrawing>> _loadLocal(
    String clientId,
    List<String> farmIds,
  ) async {
    final userId = LocalSessionIdentity.resolveUserId();
    if (userId.isEmpty) return const [];
    final db = await DatabaseHelper.instance.database;
    final farmClause = farmIds.isEmpty
        ? 'cliente_id = ?'
        : '(cliente_id = ? OR fazenda_id IN (${List.filled(farmIds.length, '?').join(', ')}))';
    final rows = await db.query(
      'drawings',
      columns: ['id', 'nome', 'area_ha', 'fazenda_id', 'geojson', 'created_at'],
      where: 'deleted_at IS NULL AND ativo = 1 AND tipo != ? AND $farmClause',
      whereArgs: ['teste', clientId, ...farmIds],
    );
    return preferOwnerDrawings(drawingsFromLocalRows(rows));
  }

  Future<List<ProducerLinkedDrawing>> _loadRemote(String clientId) async {
    final rows = await _client
        .from('drawings')
        .select('id, geometry, properties, deleted_at, created_at')
        .eq('properties->>cliente_id', clientId);
    return drawingsFromRemoteRows(rows);
  }

  /// MultiPolygon vira um talhão por parte. Polígono único permanece.
  @visibleForTesting
  static List<ProducerLinkedDrawing> drawingsKeepingEachPart(
    List<ProducerLinkedDrawing> drawings,
  ) {
    final kept = <ProducerLinkedDrawing>[];
    for (final drawing in drawings) {
      final parts = _polygonParts(drawing.geometryJson);
      if (parts.length <= 1) {
        kept.add(drawing);
        continue;
      }
      for (var i = 0; i < parts.length; i++) {
        final partName = _partName(drawing.name, i, parts.length);
        kept.add(
          ProducerLinkedDrawing(
            id: '${drawing.id}__parte_${i + 1}',
            name: partName,
            areaHa: _partAreaHa(parts[i]),
            farmId: drawing.farmId,
            groupName: drawing.groupName,
            geometryJson: jsonEncode({
              'type': 'Polygon',
              'coordinates': parts[i],
            }),
            createdAt: drawing.createdAt,
          ),
        );
      }
    }
    return kept;
  }

  @visibleForTesting
  static List<List<dynamic>> polygonPartsForTest(String? geometryJson) =>
      _polygonParts(geometryJson);

  static List<List<dynamic>> _polygonParts(String? geometryJson) {
    final raw = geometryJson?.trim() ?? '';
    if (raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const [];
      final type = decoded['type'];
      final coordinates = decoded['coordinates'];
      if (type == 'Polygon' && coordinates is List) {
        return [coordinates];
      }
      if (type == 'MultiPolygon' && coordinates is List) {
        return [
          for (final part in coordinates)
            if (part is List && part.isNotEmpty) part,
        ];
      }
    } catch (_) {
      return const [];
    }
    return const [];
  }

  static String _partName(String baseName, int index, int count) {
    final trimmed = baseName.trim();
    final base = trimmed.isEmpty ? 'Talhão' : trimmed;
    if (count <= 1) return base;
    final lower = base.toLowerCase();
    const generic = <String>{
      'talhão novo',
      'talhao novo',
      'talhão',
      'talhao',
      'novo',
      'nova',
    };
    final prefix = generic.contains(lower) ? 'Talhão' : base;
    return '$prefix ${index + 1}';
  }

  static double _partAreaHa(List<dynamic> part) {
    if (part.isEmpty || part.first is! List) return 0;
    final points = <LatLng>[];
    for (final coord in part.first as List) {
      if (coord is! List || coord.length < 2) continue;
      final lng = coord[0];
      final lat = coord[1];
      if (lng is! num || lat is! num) continue;
      points.add(LatLng(lat.toDouble(), lng.toDouble()));
    }
    return GeodesicUtils.calculateAreaHectares(points);
  }

  /// Um anel, um talhão. O mais recente com nome próprio fica.
  /// Parte de "Talhão Novo" sai quando o polígono já existe.
  @visibleForTesting
  static List<ProducerLinkedDrawing> dedupeLinkedDrawingsByRing(
    List<ProducerLinkedDrawing> drawings,
  ) {
    final withoutRing = <ProducerLinkedDrawing>[];
    final bestByRing = <String, ProducerLinkedDrawing>{};
    for (final drawing in drawings) {
      final key = linkedDrawingRingKey(drawing.geometryJson);
      if (key == null) {
        withoutRing.add(drawing);
        continue;
      }
      final current = bestByRing[key];
      if (current == null || preferLinkedDrawing(drawing, current)) {
        bestByRing[key] = drawing;
      }
    }
    return [...withoutRing, ...bestByRing.values];
  }

  /// `true` quando [candidate] deve substituir [current] no mesmo anel.
  @visibleForTesting
  static bool preferLinkedDrawing(
    ProducerLinkedDrawing candidate,
    ProducerLinkedDrawing current,
  ) {
    final candidateProper = isProperLinkedFieldName(candidate.name);
    final currentProper = isProperLinkedFieldName(current.name);
    if (candidateProper != currentProper) return candidateProper;
    final candidateAt =
        candidate.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final currentAt =
        current.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final byTime = candidateAt.compareTo(currentAt);
    if (byTime != 0) return byTime > 0;
    final candidatePart = candidate.id.contains('__parte_');
    final currentPart = current.id.contains('__parte_');
    if (candidatePart != currentPart) return !candidatePart;
    return false;
  }

  @visibleForTesting
  static bool isProperLinkedFieldName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    if (RegExp(r'^[\s\-–—/\\._]+$').hasMatch(trimmed)) return false;
    const generic = <String>{
      'talhão novo',
      'talhao novo',
      'talhão',
      'talhao',
      'novo',
      'nova',
    };
    return !generic.contains(trimmed.toLowerCase());
  }

  Future<Set<String>> _hiddenMirrorSourceIds() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'drawings',
      columns: ['id'],
      where:
          "subtipo = 'vinculo_leitura' AND (deleted_at IS NOT NULL OR ativo = 0)",
    );
    return {
      for (final row in rows)
        linkedMirrorSourceId((row['id'] as String?)?.trim() ?? ''),
    }..remove('');
  }

  /// A cópia `vinc_` só entra quando o desenho do consultor não está no aparelho.
  @visibleForTesting
  static List<ProducerLinkedDrawing> preferOwnerDrawings(
    List<ProducerLinkedDrawing> drawings,
  ) {
    const prefix = 'vinc_';
    final originals = drawings
        .map((drawing) => drawing.id)
        .where((id) => !id.startsWith(prefix))
        .toSet();
    final kept = <ProducerLinkedDrawing>[];
    for (final drawing in drawings) {
      if (!drawing.id.startsWith(prefix)) {
        kept.add(drawing);
        continue;
      }
      final sourceId = drawing.id.substring(prefix.length);
      if (originals.contains(sourceId)) continue;
      kept.add(
        ProducerLinkedDrawing(
          id: sourceId,
          name: drawing.name,
          areaHa: drawing.areaHa,
          farmId: drawing.farmId,
          groupName: drawing.groupName,
          geometryJson: drawing.geometryJson,
          createdAt: drawing.createdAt,
        ),
      );
    }
    return kept;
  }

  @visibleForTesting
  static List<ProducerLinkedDrawing> drawingsFromLocalRows(
    List<Map<String, Object?>> rows,
  ) {
    return rows
        .map((row) {
          final id = (row['id'] as String?)?.trim() ?? '';
          if (id.isEmpty) return null;
          final name = (row['nome'] as String?)?.trim() ?? '';
          return ProducerLinkedDrawing(
            id: id,
            name: name.isEmpty ? 'Talhão' : name,
            areaHa: _asDouble(row['area_ha']),
            farmId: (row['fazenda_id'] as String?)?.trim(),
            geometryJson: linkedFieldGeometryJson(row['geojson']),
            createdAt: _asDate(row['created_at']),
          );
        })
        .whereType<ProducerLinkedDrawing>()
        .toList(growable: false);
  }

  @visibleForTesting
  static List<ProducerLinkedDrawing> drawingsFromRemoteRows(Object? rows) {
    final list = rows is List ? rows : const [];
    final drawings = <ProducerLinkedDrawing>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      if (row['deleted_at'] != null) continue;
      final id = (row['id'] as String?)?.trim() ?? '';
      if (id.isEmpty) continue;
      final props = _decodeJsonMap(row['properties']);
      if (props == null) continue;
      final tipo = (props['tipo'] as String?)?.trim().toLowerCase();
      if (tipo == 'teste') continue;
      if (props['ativo'] == false) continue;
      final name = (props['nome'] as String?)?.trim() ?? '';
      drawings.add(
        ProducerLinkedDrawing(
          id: id,
          name: name.isEmpty ? 'Talhão' : name,
          areaHa: _asDouble(props['area_ha']),
          farmId: (props['fazenda_id'] as String?)?.trim(),
          groupName: (props['grupo'] as String?)?.trim(),
          geometryJson: linkedFieldGeometryJson(row['geometry']),
          createdAt: _asDate(row['created_at']),
        ),
      );
    }
    return drawings;
  }

  static Map<String, dynamic>? _decodeJsonMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static double _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _asDate(Object? value) {
    if (value is DateTime) return value;
    final raw = value?.toString().trim() ?? '';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }
}

/// Id do desenho do consultor por trás da cópia `vinc_`.
String linkedMirrorSourceId(String id) {
  const prefix = 'vinc_';
  final trimmed = id.trim();
  if (trimmed.startsWith(prefix)) return trimmed.substring(prefix.length);
  return trimmed;
}

/// Anel externo normalizado. O mesmo polígono, nos dois sentidos, tem a mesma chave.
@visibleForTesting
String? linkedDrawingRingKey(String? geometryJson) {
  final parts = ProducerLinkedDrawingLoader.polygonPartsForTest(geometryJson);
  if (parts.isEmpty) return null;
  final keys = <String>[
    for (final part in parts)
      if (_ringKey(part) case final key?) key,
  ]..sort();
  if (keys.isEmpty) return null;
  return keys.join('|');
}

String? _ringKey(List<dynamic> part) {
  if (part.isEmpty || part.first is! List) return null;
  final points = <(int, int)>[];
  for (final coord in part.first as List) {
    if (coord is! List || coord.length < 2) continue;
    final lng = coord[0];
    final lat = coord[1];
    if (lng is! num || lat is! num) continue;
    points.add(((lng * 1e5).round(), (lat * 1e5).round()));
  }
  while (points.length >= 2 && points.first == points.last) {
    points.removeLast();
  }
  if (points.length < 3) return null;
  final forward = _encodeRing(points);
  final backward = _encodeRing(points.reversed.toList());
  return forward.compareTo(backward) <= 0 ? forward : backward;
}

String _encodeRing(List<(int, int)> ring) {
  var start = 0;
  for (var i = 1; i < ring.length; i++) {
    final point = ring[i];
    final current = ring[start];
    if (point.$1 < current.$1 ||
        (point.$1 == current.$1 && point.$2 < current.$2)) {
      start = i;
    }
  }
  final rotated = [...ring.sublist(start), ...ring.sublist(0, start)];
  return rotated.map((point) => '${point.$1},${point.$2}').join(';');
}
