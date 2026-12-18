import 'dart:async';
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/infra/preferences_service.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/utils/app_logger.dart';
import '../../domain/models/drawing_models.dart';
import '../../domain/models/teste_execucao.dart';

class DrawingOwnershipPolicy {
  const DrawingOwnershipPolicy._();

  static const orphanUserId = '';

  /// Cópia local só para o produtor ver o contorno offline.
  /// Não entra no mapa do dono e não sobe no sync.
  static const linkedMirrorSubtipo = 'vinculo_leitura';
  static const linkedMirrorIdPrefix = 'vinc_';

  static String normalizeSyncStatusForWrite({
    required String persistedUserId,
    required SyncStatus currentSyncStatus,
  }) {
    if (persistedUserId.isNotEmpty) return currentSyncStatus.toJson();
    if (currentSyncStatus == SyncStatus.synced) {
      return SyncStatus.local_only.toJson();
    }
    if (currentSyncStatus == SyncStatus.pending_sync) {
      return SyncStatus.local_only.toJson();
    }
    return currentSyncStatus.toJson();
  }

  static String buildOwnedOrOrphanWhereClause(String scopedUserId) {
    if (scopedUserId.isEmpty) {
      return "user_id = '$orphanUserId'";
    }
    return 'user_id = ?';
  }

  static List<Object?> buildOwnedOrOrphanWhereArgs(String scopedUserId) {
    if (scopedUserId.isEmpty) return const <Object?>[];
    return [scopedUserId];
  }
}

class DrawingLocalIdentityStore {
  DrawingLocalIdentityStore({PreferencesService? preferences})
    : _preferences = preferences;

  static const _lastKnownUserIdKey = 'drawing_last_known_user_id_v1';
  static String? _ephemeralLastKnownUserId;

  final PreferencesService? _preferences;

  String resolveScopedUserId({required String? currentUserId}) {
    final normalizedCurrent = currentUserId?.trim() ?? '';
    if (normalizedCurrent.isNotEmpty) {
      _persistLastKnownUserId(normalizedCurrent);
      return normalizedCurrent;
    }

    final lastKnownUserId = _readLastKnownUserId();
    if (lastKnownUserId.isNotEmpty) {
      return lastKnownUserId;
    }

    return DrawingOwnershipPolicy.orphanUserId;
  }

  static void resetEphemeralStateForTest() {
    _ephemeralLastKnownUserId = null;
  }

  String _readLastKnownUserId() {
    final persisted =
        _preferences?.getString(_lastKnownUserIdKey)?.trim() ?? '';
    if (persisted.isNotEmpty) return persisted;
    return _ephemeralLastKnownUserId?.trim() ?? '';
  }

  void _persistLastKnownUserId(String userId) {
    _ephemeralLastKnownUserId = userId;
    if (_preferences == null) return;
    unawaited(_preferences.setString(_lastKnownUserIdKey, userId));
  }
}

class DrawingLocalStore {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final DrawingLocalIdentityStore _identityStore;

  DrawingLocalStore({DrawingLocalIdentityStore? identityStore})
    : _identityStore = identityStore ?? DrawingLocalIdentityStore();

  Future<void> insert(DrawingFeature feature) async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    await db.insert('drawings', {
      ..._toRow(feature),
      'user_id': userId,
      'sync_status': DrawingOwnershipPolicy.normalizeSyncStatusForWrite(
        persistedUserId: userId,
        currentSyncStatus: feature.properties.syncStatus,
      ),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _logFallbackIdentityIfNeeded('insert', feature.id, userId);
  }

  /// Dono gravado na linha, sem filtrar a conta da sessão.
  Future<String?> ownerOf(String id) async {
    if (id.trim().isEmpty) return null;
    final db = await _dbHelper.database;
    final rows = await db.query(
      'drawings',
      columns: ['user_id'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final owner = (rows.first['user_id'] as String?)?.trim() ?? '';
    return owner;
  }

  /// Devolve a linha ao consultor. Não mexe na geometria nem marca push.
  Future<void> restoreDrawingOwner({
    required String id,
    required String ownerUserId,
  }) async {
    final owner = ownerUserId.trim();
    if (id.trim().isEmpty || owner.isEmpty) return;
    final db = await _dbHelper.database;
    await db.update(
      'drawings',
      {'user_id': owner, 'sync_status': SyncStatus.synced.toJson()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Cópia própria do talhão compartilhado com outro consultor. ADR-079.
  /// Id novo, sem prefixo `vinc_`, e entra no sync desta conta.
  Future<void> insertOwnedSharedCopy(DrawingFeature feature) async {
    if (feature.id.startsWith(DrawingOwnershipPolicy.linkedMirrorIdPrefix)) {
      return;
    }
    await insert(
      DrawingFeature(
        id: feature.id,
        geometry: feature.geometry,
        properties: feature.properties.copyWith(
          syncStatus: SyncStatus.pending_sync,
          subtipo:
              feature.properties.subtipo ==
                  DrawingOwnershipPolicy.linkedMirrorSubtipo
              ? null
              : feature.properties.subtipo,
        ),
      ),
    );
  }

  /// Cópia offline com outro id. A linha do consultor permanece intacta.
  Future<void> insertLinkedMirror(DrawingFeature feature) async {
    if (feature.id.startsWith(DrawingOwnershipPolicy.linkedMirrorIdPrefix)) {
      return;
    }
    final mirrorId =
        '${DrawingOwnershipPolicy.linkedMirrorIdPrefix}${feature.id}';
    if (await ownerOf(mirrorId) != null) return;
    final mirror = DrawingFeature(
      id: mirrorId,
      geometry: feature.geometry,
      properties: feature.properties.copyWith(
        syncStatus: SyncStatus.synced,
        subtipo: DrawingOwnershipPolicy.linkedMirrorSubtipo,
      ),
    );
    await insert(mirror);
  }

  /// Remove só a cópia de leitura. O desenho do consultor fica.
  Future<void> deleteLinkedMirror(String sourceId) async {
    await deleteLinkedMirrorsForSource(sourceId);
  }

  /// Origens de cadastro compartilhado já copiadas para esta conta. ADR-079.
  /// Tabela ausente conta como conjunto vazio.
  /// Origem com mapa de ids `kind = client` também conta, mesmo sem a linha
  /// final em `shared_consultant_cadastros`.
  Future<Set<String>> loadMaterializedSharedSourceClientIds() async {
    final userId = _resolveScopedUserId();
    if (userId.isEmpty) return {};
    final ids = <String>{};
    try {
      final db = await _dbHelper.database;
      ids.addAll(
        await _sourceClientIdsFromSharedTable(
          db,
          table: 'shared_consultant_cadastros',
          userId: userId,
        ),
      );
      ids.addAll(
        await _sourceClientIdsFromSharedTable(
          db,
          table: 'shared_consultant_cadastro_ids',
          userId: userId,
          kind: 'client',
        ),
      );
    } catch (_) {
      return ids;
    }
    return ids;
  }

  Future<Set<String>> _sourceClientIdsFromSharedTable(
    Database db, {
    required String table,
    required String userId,
    String? kind,
  }) async {
    try {
      final rows = await db.query(
        table,
        columns: ['source_client_id'],
        where: kind == null ? 'user_id = ?' : 'user_id = ? AND kind = ?',
        whereArgs: kind == null ? [userId] : [userId, kind],
      );
      return {
        for (final row in rows)
          if (((row['source_client_id'] as String?)?.trim() ?? '').isNotEmpty)
            (row['source_client_id'] as String).trim(),
      };
    } catch (_) {
      return {};
    }
  }

  /// Apaga as cópias `vinc_` de um cliente compartilhado. O desenho do dono fica.
  Future<void> deleteLinkedMirrorsForClient(String clientId) async {
    final id = clientId.trim();
    if (id.isEmpty) return;
    final userId = _resolveScopedUserId();
    if (userId.isEmpty) return;
    final db = await _dbHelper.database;
    final rows = await db.query(
      'drawings',
      columns: ['id'],
      where: 'subtipo = ? AND cliente_id = ? AND user_id = ?',
      whereArgs: [DrawingOwnershipPolicy.linkedMirrorSubtipo, id, userId],
    );
    final sources = <String>{};
    for (final row in rows) {
      final drawingId = (row['id'] as String?)?.trim() ?? '';
      if (drawingId.isEmpty) continue;
      sources.add(drawingId);
    }
    for (final source in sources) {
      await deleteLinkedMirrorsForSource(source);
    }
  }

  /// Apaga a cópia única e as partes `vinc_<id>__parte_*`.
  /// O desenho do consultor fica.
  Future<void> deleteLinkedMirrorsForSource(String sourceId) async {
    final raw = sourceId.trim();
    if (raw.isEmpty) return;
    final userId = _resolveScopedUserId();
    if (userId.isEmpty) return;
    final source = raw.startsWith(DrawingOwnershipPolicy.linkedMirrorIdPrefix)
        ? raw.substring(DrawingOwnershipPolicy.linkedMirrorIdPrefix.length)
        : raw;
    if (source.isEmpty) return;
    final mirrorId = '${DrawingOwnershipPolicy.linkedMirrorIdPrefix}$source';
    final db = await _dbHelper.database;
    await db.delete(
      'drawings',
      where: '(id = ? OR id GLOB ?) AND subtipo = ? AND user_id = ?',
      whereArgs: [
        mirrorId,
        '${mirrorId}__parte_*',
        DrawingOwnershipPolicy.linkedMirrorSubtipo,
        userId,
      ],
    );
  }

  Future<void> update(DrawingFeature feature) async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final payload = {
      ..._toRow(feature),
      'user_id': userId,
      'sync_status': DrawingOwnershipPolicy.normalizeSyncStatusForWrite(
        persistedUserId: userId,
        currentSyncStatus: feature.properties.syncStatus,
      ),
    };
    final affected = await db.update(
      'drawings',
      payload,
      where:
          'id = ? AND ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)}',
      whereArgs: [
        feature.id,
        ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      ],
    );
    if (affected == 0) {
      await db.insert(
        'drawings',
        payload,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    _logFallbackIdentityIfNeeded('update', feature.id, userId);
  }

  Future<void> delete(String id) async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final rows = await db.query(
      'drawings',
      where:
          'id = ? AND ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)}',
      whereArgs: [
        id,
        ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      ],
      limit: 1,
    );
    if (rows.isEmpty) {
      AppLogger.warning(
        'DrawingLocalStore.delete encontrou 0 registros [id=$id scopedUser=$userId]',
        tag: 'DrawingLocalStore',
      );
      return;
    }

    final row = rows.first;
    final syncStatus = SyncStatus.fromJson(row['sync_status'] as String);
    final now = DateTime.now().toIso8601String();

    if (syncStatus == SyncStatus.local_only) {
      await db.delete(
        'drawings',
        where:
            'id = ? AND ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)}',
        whereArgs: [
          id,
          ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
        ],
      );
      return;
    }

    await db.update(
      'drawings',
      {
        'deleted_at': now,
        'ativo': 0,
        'sync_status': SyncStatus.deleted_local.toJson(),
        'updated_at': now,
      },
      where:
          'id = ? AND ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)}',
      whereArgs: [
        id,
        ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      ],
    );
  }

  Future<DrawingFeature?> getByIdForSync(String id) async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'drawings',
      where:
          'id = ? AND ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)}',
      whereArgs: [
        id,
        ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      ],
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return _fromRow(maps.first);
    }
    return null;
  }

  Future<DrawingFeature?> getById(String id) async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'drawings',
      where:
          'id = ? AND ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)} '
          'AND deleted_at IS NULL',
      whereArgs: [
        id,
        ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      ],
    );

    if (maps.isNotEmpty) {
      return _fromRow(maps.first);
    }
    return null;
  }

  Future<List<DrawingFeature>> getAll() async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'drawings',
      where:
          '${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)} '
          'AND deleted_at IS NULL AND ativo = 1 '
          "AND (subtipo IS NULL OR subtipo != '${DrawingOwnershipPolicy.linkedMirrorSubtipo}')",
      whereArgs: DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      orderBy: 'updated_at DESC',
    );

    return maps.map((e) => _fromRow(e)).toList();
  }

  /// Cópias do vínculo já gravadas neste aparelho. Entram no mapa do produtor
  /// para a barra de desenho. Ficam fora de [getAll] e de [getPendingSync].
  /// Origem já copiada para esta conta (ADR-079) não devolve `vinc_`.
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final maps = await db.query(
      'drawings',
      where:
          '${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)} '
          'AND deleted_at IS NULL AND ativo = 1 '
          "AND subtipo = '${DrawingOwnershipPolicy.linkedMirrorSubtipo}'",
      whereArgs: DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      orderBy: 'updated_at DESC',
    );
    final materialized = await loadMaterializedSharedSourceClientIds();
    return [
      for (final row in maps)
        if (!_isMaterializedLinkedMirror(row, materialized)) _fromRow(row),
    ];
  }

  bool _isMaterializedLinkedMirror(
    Map<String, dynamic> row,
    Set<String> materialized,
  ) {
    if (materialized.isEmpty) return false;
    final clientId = (row['cliente_id'] as String?)?.trim() ?? '';
    return clientId.isNotEmpty && materialized.contains(clientId);
  }

  /// Ids próprios já sincronizados (cota ADR-066) — sem espelhos `vinc_`.
  Future<Set<String>> listSyncedActiveDrawingIds() async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final rows = await db.query(
      'drawings',
      columns: ['id'],
      where:
          '${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)} '
          "AND sync_status = 'synced' AND deleted_at IS NULL AND ativo = 1 "
          "AND (subtipo IS NULL OR subtipo != '${DrawingOwnershipPolicy.linkedMirrorSubtipo}')",
      whereArgs: DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
    );
    return {for (final row in rows) row['id']! as String};
  }

  Future<List<DrawingFeature>> getPendingSync() async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'drawings',
      where:
          "${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)} "
          "AND sync_status IN ('pending_sync', 'local_only', 'deleted_local', 'conflict') "
          "AND (subtipo IS NULL OR subtipo != '${DrawingOwnershipPolicy.linkedMirrorSubtipo}')",
      whereArgs: DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
    );
    return maps.map((e) => _fromRow(e)).toList();
  }

  /// Retorna a soma de area_ha de todos os drawings vinculados a [clienteId].
  /// Drawings com area_ha NULL são ignorados na soma.
  /// Polígono `tipo = teste` fica de fora: o talhão de baixo continua na soma.
  /// Retorna 0.0 se não houver nenhum drawing vinculado.
  Future<double> getTotalAreaByClienteId(String clienteId) async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final result = await db.rawQuery(
      'SELECT COALESCE(SUM(area_ha), 0.0) AS total '
      'FROM drawings '
      'WHERE ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)} '
      'AND cliente_id = ? AND deleted_at IS NULL '
      "AND (tipo IS NULL OR tipo != 'teste') "
      "AND (subtipo IS NULL OR subtipo != '${DrawingOwnershipPolicy.linkedMirrorSubtipo}')",
      [
        ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
        clienteId,
      ],
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  /// Atualiza SOMENTE area_total do cliente no banco local.
  Future<void> updateClientAreaTotal(String clientId, double areaTotal) async {
    final userId = _resolveScopedUserId();
    final db = await _dbHelper.database;
    final affected = await db.update(
      'clients',
      {
        'area_total': areaTotal,
        'updated_at': DateTime.now().toIso8601String(),
        'sync_status': 1,
      },
      where:
          'id = ? AND ${DrawingOwnershipPolicy.buildOwnedOrOrphanWhereClause(userId)}',
      whereArgs: [
        clientId,
        ...DrawingOwnershipPolicy.buildOwnedOrOrphanWhereArgs(userId),
      ],
    );
    if (affected == 0) {
      AppLogger.warning(
        'DrawingLocalStore.updateClientAreaTotal encontrou 0 clientes [clientId=$clientId scopedUser=$userId]',
        tag: 'DrawingLocalStore',
      );
    }
  }

  /// Atribui ao usuário logado só desenhos gravados sem sessão (`user_id` vazio).
  ///
  /// Linha de outro usuário não muda. Tombstone `deleted_local` ganha o id
  /// e mantém o status, para o push não recriar o polígono.
  Future<int> adoptOrphanDrawings(String userId) async {
    final normalized = userId.trim();
    if (normalized.isEmpty) return 0;
    final db = await _dbHelper.database;
    final claimed = await db.update(
      'drawings',
      {'user_id': normalized, 'sync_status': SyncStatus.pending_sync.toJson()},
      where: "user_id = '' AND sync_status != ?",
      whereArgs: [SyncStatus.deleted_local.toJson()],
    );
    final tombstones = await db.update(
      'drawings',
      {'user_id': normalized},
      where: "user_id = '' AND sync_status = ?",
      whereArgs: [SyncStatus.deleted_local.toJson()],
    );
    return claimed + tombstones;
  }

  String _resolveScopedUserId() {
    // Fonte única: LocalSessionIdentity (prefs + lastKnown no bootstrap).
    return _identityStore.resolveScopedUserId(
      currentUserId: LocalSessionIdentity.resolveUserId(),
    );
  }

  void _logFallbackIdentityIfNeeded(
    String action,
    String featureId,
    String userId,
  ) {
    final hydratedUserId =
        Supabase.instance.client.auth.currentUser?.id.trim() ?? '';
    if (hydratedUserId.isNotEmpty || userId.isEmpty) {
      if (userId.isEmpty) {
        AppLogger.warning(
          'DrawingLocalStore.$action persisted orphan local drawing [id=$featureId]',
          tag: 'DrawingLocalStore',
        );
      }
      return;
    }
    AppLogger.warning(
      'DrawingLocalStore.$action usando last known user sem sessao hidratada '
      '[id=$featureId scopedUser=$userId]',
      tag: 'DrawingLocalStore',
    );
  }

  Map<String, dynamic> _toRow(DrawingFeature f) {
    return {
      'id': f.id,
      'nome': f.properties.nome,
      'tipo': f.properties.tipo.toJson(),
      'origem': f.properties.origem.toJson(),
      'status': f.properties.status.toJson(),
      'geojson': jsonEncode(f.geometry.toJson()),
      'area_ha': f.properties.areaHa,
      'autor_id': f.properties.autorId,
      'autor_tipo': f.properties.autorTipo.toJson(),
      'cliente_id': f.properties.clienteId,
      'fazenda_id': f.properties.fazendaId,
      'sync_status': f.properties.syncStatus.toJson(),
      'versao': f.properties.versao,
      'subtipo': f.properties.subtipo,
      'raio_metros': f.properties.raioMetros,
      'cor': f.properties.cor,
      'created_at': f.properties.createdAt.toIso8601String(),
      'updated_at': f.properties.updatedAt.toIso8601String(),
      'versao_anterior_id': f.properties.versaoAnteriorId,
      'ativo': f.properties.ativo ? 1 : 0,
      // 🌱 Sprint 6
      'cultura': f.properties.cultura,
      'material': f.properties.material,
      'safra': f.properties.safra,
      'data_plantio': f.properties.dataPlantio,
      'data_emergencia': f.properties.dataEmergencia,
      'ciclo_dias': f.properties.cicloDias,
      'soil_sampling_scheme': f.properties.soilSamplingScheme,
      'rec_by_nutrient': f.properties.recByNutrient != null
          ? jsonEncode(f.properties.recByNutrient)
          : null,
    };
  }

  DrawingFeature _fromRow(Map<String, dynamic> row) {
    // Reconstruct Geometry
    final geoJson = jsonDecode(row['geojson'] as String);
    final geometry = DrawingGeometry.fromJson(geoJson);

    // Reconstruct Properties
    final properties = DrawingProperties(
      nome: row['nome'],
      tipo: DrawingType.fromJson(row['tipo']),
      origem: DrawingOrigin.fromJson(row['origem']),
      status: DrawingStatus.fromJson(row['status']),
      autorId: row['autor_id'],
      autorTipo: AuthorType.fromJson(row['autor_tipo']),
      areaHa: row['area_ha'],
      versao: row['versao'],
      ativo: row['ativo'] == 1,
      createdAt: DateTime.parse(row['created_at']),
      updatedAt: DateTime.parse(row['updated_at']),
      syncStatus: SyncStatus.fromJson(row['sync_status']),
      subtipo: row['subtipo'],
      raioMetros: row['raio_metros'],
      cor: _corFromRow(row['cor']),
      versaoAnteriorId: row['versao_anterior_id'],
      clienteId: row['cliente_id'] as String?,
      fazendaId: row['fazenda_id'] as String?,
      // 🌱 Sprint 6
      cultura: row['cultura'] as String?,
      material: row['material'] as String?,
      safra: row['safra'] as String?,
      dataPlantio: row['data_plantio'] as String?,
      dataEmergencia: row['data_emergencia'] as String?,
      cicloDias: _cicloDiasFromRow(row['ciclo_dias']),
      soilSamplingScheme: row['soil_sampling_scheme'] as String?,
      recByNutrient: row['rec_by_nutrient'] != null
          ? Map<String, double>.from(
              (jsonDecode(row['rec_by_nutrient'] as String) as Map).map(
                (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
              ),
            )
          : null,
    );

    return DrawingFeature(
      id: row['id'],
      geometry: geometry,
      properties: properties,
    );
  }
}

int? _cicloDiasFromRow(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

int? _corFromRow(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

/// Persistência local de [TesteExecucao].
class TesteExecucaoLocalStore {
  TesteExecucaoLocalStore({
    DatabaseHelper? dbHelper,
    DrawingLocalIdentityStore? identityStore,
  }) : _dbHelper = dbHelper ?? DatabaseHelper.instance,
       _identityStore = identityStore ?? DrawingLocalIdentityStore();

  final DatabaseHelper _dbHelper;
  final DrawingLocalIdentityStore _identityStore;

  Future<void> insert(TesteExecucao row) async {
    final db = await _dbHelper.database;
    final userId = _resolveScopedUserId();
    await db.insert('teste_execucoes', {
      ..._toRow(row),
      'user_id': userId,
      'sync_status': DrawingOwnershipPolicy.normalizeSyncStatusForWrite(
        persistedUserId: userId,
        currentSyncStatus: row.syncStatus,
      ),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> update(TesteExecucao row) async {
    final db = await _dbHelper.database;
    final userId = _resolveScopedUserId();
    await db.update(
      'teste_execucoes',
      {
        ..._toRow(row),
        'user_id': userId,
        'sync_status': DrawingOwnershipPolicy.normalizeSyncStatusForWrite(
          persistedUserId: userId,
          currentSyncStatus: row.syncStatus,
        ),
      },
      where: 'id = ?',
      whereArgs: [row.id],
    );
  }

  Future<TesteExecucao?> getById(String id) async {
    if (id.trim().isEmpty) return null;
    final db = await _dbHelper.database;
    final rows = await db.query(
      'teste_execucoes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<List<TesteExecucao>> findByDrawingId(String drawingId) async {
    if (drawingId.trim().isEmpty) return const [];
    final db = await _dbHelper.database;
    final userId = _resolveScopedUserId();
    final rows = await db.query(
      'teste_execucoes',
      where: 'drawing_id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: [drawingId, userId],
      orderBy: 'atualizado_em DESC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<List<TesteExecucao>> getPendingSync() async {
    final db = await _dbHelper.database;
    final userId = _resolveScopedUserId();
    final rows = await db.query(
      'teste_execucoes',
      where: 'user_id = ? AND sync_status = ?',
      whereArgs: [userId, SyncStatus.pending_sync.toJson()],
    );
    return rows.map(_fromRow).toList();
  }

  String _resolveScopedUserId() {
    return _identityStore.resolveScopedUserId(
      currentUserId: LocalSessionIdentity.resolveUserId(),
    );
  }

  Map<String, dynamic> _toRow(TesteExecucao row) {
    return {
      'id': row.id,
      'drawing_id': row.drawingId,
      'talhao': row.talhao,
      'implementacao': row.implementacao,
      'foto_url': row.fotoUrl,
      'criado_em': row.criadoEm.toIso8601String(),
      'atualizado_em': row.atualizadoEm.toIso8601String(),
      'deleted_at': row.deletedAt?.toIso8601String(),
    };
  }

  TesteExecucao _fromRow(Map<String, dynamic> row) {
    return TesteExecucao(
      id: row['id'] as String,
      drawingId: row['drawing_id'] as String,
      userId: (row['user_id'] as String?) ?? '',
      syncStatus: SyncStatus.fromJson(row['sync_status'] as String),
      talhao: row['talhao'] as String?,
      implementacao: row['implementacao'] as String?,
      fotoUrl: row['foto_url'] as String?,
      criadoEm: DateTime.parse(row['criado_em'] as String),
      atualizadoEm: DateTime.parse(row['atualizado_em'] as String),
      deletedAt: row['deleted_at'] != null
          ? DateTime.tryParse(row['deleted_at'] as String)
          : null,
    );
  }
}
