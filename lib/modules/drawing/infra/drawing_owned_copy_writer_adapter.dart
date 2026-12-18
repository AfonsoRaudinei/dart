import 'dart:convert';

import 'package:soloforte_app/core/contracts/i_drawing_owned_copy_writer.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

/// Drawing grava a cópia própria do talhão compartilhado. ADR-079.
class DrawingOwnedCopyWriterAdapter implements IDrawingOwnedCopyWriter {
  DrawingOwnedCopyWriterAdapter(this._store);

  final DrawingLocalStore _store;

  @override
  Future<String?> insertOwnedSharedCopy({
    required Map<String, dynamic> sourceDrawing,
    required String localDrawingId,
    required String localClientId,
    String? localFarmId,
    required String userId,
  }) async {
    final localId = localDrawingId.trim();
    final clientId = localClientId.trim();
    final ownerId = userId.trim();
    if (localId.isEmpty || clientId.isEmpty || ownerId.isEmpty) return null;
    if (localId.startsWith(DrawingOwnershipPolicy.linkedMirrorIdPrefix)) {
      return null;
    }

    final geometry = _geometryOf(sourceDrawing);
    if (geometry == null) {
      throw StateError('Talhão compartilhado sem geometria.');
    }

    final props = _asMap(sourceDrawing['properties']);
    final now = DateTime.now().toUtc();
    final createdAt =
        DateTime.tryParse('${sourceDrawing['created_at'] ?? ''}')?.toUtc() ??
        now;
    final feature = DrawingFeature(
      id: localId,
      geometry: geometry,
      properties: DrawingProperties(
        nome:
            _firstText(props, const ['nome']) ??
            _firstText(sourceDrawing, const ['nome']) ??
            'Talhão',
        tipo: _tipo(props['tipo'] ?? sourceDrawing['tipo']),
        origem: _origem(props['origem'] ?? sourceDrawing['origem']),
        status: _status(props['status'] ?? sourceDrawing['status']),
        autorId: ownerId,
        autorTipo: _autorTipo(
          props['autor_tipo'] ?? sourceDrawing['autor_tipo'],
        ),
        clienteId: clientId,
        fazendaId: localFarmId,
        areaHa: _asDouble(props['area_ha'] ?? sourceDrawing['area_ha']),
        versao: _asInt(props['versao'] ?? sourceDrawing['versao']) ?? 1,
        ativo: true,
        createdAt: createdAt,
        updatedAt: now,
        syncStatus: SyncStatus.pending_sync,
        subtipo: _subtipo(props['subtipo']),
        raioMetros: _asDoubleOrNull(props['raio_metros']),
        cor: _asInt(props['cor']),
        cultura: _textOrNull(props['cultura']),
        material: _textOrNull(props['material']),
        safra: _textOrNull(props['safra']),
        dataPlantio: _textOrNull(props['data_plantio']),
        dataEmergencia: _textOrNull(props['data_emergencia']),
        cicloDias: _asInt(props['ciclo_dias']),
      ),
    );
    await _store.insertOwnedSharedCopy(feature);
    return localId;
  }

  static DrawingGeometry? _geometryOf(Map<String, dynamic> drawing) {
    final raw = drawing['geometry'] ?? drawing['geojson'];
    if (raw == null) return null;
    final map = raw is String
        ? jsonDecode(raw)
        : raw is Map
        ? raw
        : null;
    if (map is! Map) return null;
    return DrawingGeometry.fromJson(Map<String, dynamic>.from(map));
  }

  static DrawingType _tipo(Object? value) {
    final text = _text(value);
    for (final item in DrawingType.values) {
      if (item.name == text) return item;
    }
    return DrawingType.talhao;
  }

  static DrawingOrigin _origem(Object? value) {
    final text = _text(value);
    for (final item in DrawingOrigin.values) {
      if (item.name == text) return item;
    }
    if (text.contains('kml')) return DrawingOrigin.importacao_kml;
    if (text.contains('kmz')) return DrawingOrigin.importacao_kmz;
    return DrawingOrigin.desenho_manual;
  }

  static DrawingStatus _status(Object? value) {
    final text = _text(value);
    for (final item in DrawingStatus.values) {
      if (item.name == text) return item;
    }
    return DrawingStatus.aprovado;
  }

  static AuthorType _autorTipo(Object? value) {
    final text = _text(value);
    for (final item in AuthorType.values) {
      if (item.name == text) return item;
    }
    return AuthorType.consultor;
  }

  static String? _subtipo(Object? value) {
    final text = _text(value);
    if (text.isEmpty || text == DrawingOwnershipPolicy.linkedMirrorSubtipo) {
      return null;
    }
    return text;
  }
}

String _text(Object? value) => value?.toString().trim() ?? '';

String? _textOrNull(Object? value) {
  final text = _text(value);
  return text.isEmpty ? null : text;
}

String? _firstText(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final text = _text(map[key]);
    if (text.isNotEmpty) return text;
  }
  return null;
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is String && value.trim().isNotEmpty) {
    final decoded = jsonDecode(value);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  }
  return {};
}

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

double? _asDoubleOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

int? _asInt(Object? value) {
  if (value == null) return null;
  if (value is bool) return value ? 1 : 0;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}
