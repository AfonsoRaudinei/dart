import 'dart:convert';

import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_migrations_v63.dart';
import 'package:soloforte_app/core/services/sync_status_contract.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_repository.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_sync_service.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/models/relatorio_status.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/models/relatorio_tecnico.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/repositories/relatorio_repository_impl.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

const _perfilKeys = {
  'perfil_dominante',
  'perfil_secundario',
  'perfil_pontos_a',
  'perfil_pontos_b',
  'perfil_pontos_c',
  'perfil_pontos_d',
  'perfil_atualizado_em',
};

/// Grava o cadastro copiado na conta de quem recebe. ADR-079.
class SharedConsultantCadastroWriterAdapter
    implements ISharedConsultantCadastroWriter {
  SharedConsultantCadastroWriterAdapter({
    DatabaseHelper? databaseHelper,
    OccurrenceRepository? occurrenceRepository,
    RelatorioRepositoryImpl? relatorioRepository,
    Uuid? uuid,
    String Function()? userId,
  }) : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
       _occurrenceRepository = occurrenceRepository ?? OccurrenceRepository(),
       _relatorioRepository = relatorioRepository ?? RelatorioRepositoryImpl(),
       _uuid = uuid ?? const Uuid(),
       _userId = userId ?? LocalSessionIdentity.resolveUserId;

  final DatabaseHelper _databaseHelper;
  final OccurrenceRepository _occurrenceRepository;
  final RelatorioRepositoryImpl _relatorioRepository;
  final Uuid _uuid;
  final String Function() _userId;

  @override
  Future<String?> materialize(SharedConsultantCadastroPayload payload) async {
    final userId = payload.receiverUserId.trim().isNotEmpty
        ? payload.receiverUserId.trim()
        : _userId().trim();
    final sourceId = payload.sourceClientId.trim();
    if (userId.isEmpty || sourceId.isEmpty) return null;

    final existing = await localClientIdForSource(sourceId);
    if (existing != null) return existing;

    final db = await _databaseHelper.database;
    final localClientId = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final farmIds = <String, String>{};
    final fieldIds = <String, String>{};
    final occurrenceIds = <String, String>{};

    await db.transaction((txn) async {
      await txn.insert(
        'clients',
        _clientRow(payload.client, localClientId, userId, now),
      );
      if (payload.shareFarms || payload.shareFields) {
        for (final farm in payload.farms) {
          final sourceFarmId = _text(farm['id']);
          if (sourceFarmId.isEmpty) continue;
          final localFarmId = _uuid.v4();
          farmIds[sourceFarmId] = localFarmId;
          await txn.insert(
            'farms',
            _farmRow(farm, localFarmId, localClientId, userId, now),
          );
          await _rememberId(
            txn,
            userId,
            sourceId,
            'farm',
            sourceFarmId,
            localFarmId,
          );
        }
      }
      if (payload.shareFields) {
        for (final field in payload.fields) {
          final sourceFieldId = _text(field['id']);
          final sourceFarmId = _text(field['fazenda_id'] ?? field['farm_id']);
          final localFarmId = farmIds[sourceFarmId];
          if (sourceFieldId.isEmpty || localFarmId == null) continue;
          final localFieldId = _uuid.v4();
          fieldIds[sourceFieldId] = localFieldId;
          await txn.insert(
            'fields',
            _fieldRow(field, localFieldId, localFarmId, userId, now),
          );
          await _rememberId(
            txn,
            userId,
            sourceId,
            'field',
            sourceFieldId,
            localFieldId,
          );
        }
        for (final drawing in payload.drawings) {
          await _insertDrawing(
            txn,
            drawing,
            userId: userId,
            localClientId: localClientId,
            farmIds: farmIds,
            now: now,
            sourceClientId: sourceId,
          );
        }
      }
      if (payload.shareFarms || payload.shareFields) {
        for (final cultura in payload.culturas) {
          final sourceCulturaId = _text(cultura['id']);
          if (sourceCulturaId.isEmpty) continue;
          final localCulturaId = _uuid.v4();
          await txn.insert('client_culturas', {
            'id': localCulturaId,
            'user_id': userId,
            'client_id': localClientId,
            'cultura': cultura['cultura'] ?? '',
            'area_ha': cultura['area_ha'] ?? 0,
            'variedade': cultura['variedade'],
            'safra': cultura['safra'],
            'observacao': cultura['observacao'],
            'created_at': cultura['created_at'] ?? now,
            'updated_at': now,
          });
          await _rememberId(
            txn,
            userId,
            sourceId,
            'cultura',
            sourceCulturaId,
            localCulturaId,
          );
        }
      }
      await txn.insert(DatabaseMigrationsV63.originTable, {
        'user_id': userId,
        'source_client_id': sourceId,
        'local_client_id': localClientId,
        'source_consultor_user_id': payload.sourceConsultorUserId,
        'shared_by_name': payload.sharedByName,
        'link_id': payload.linkId,
        'notice_active': 1,
        'created_at': now,
      });
    });

    if (payload.shareOccurrences) {
      for (final remote in payload.occurrences) {
        final sourceOccId = _text(remote['id']);
        if (sourceOccId.isEmpty) continue;
        final localOccId = _uuid.v4();
        occurrenceIds[sourceOccId] = localOccId;
        final mapped = OccurrenceRemoteMapper.fromRemote(
          remote,
          localId: localOccId,
          cachedByUserId: null,
        );
        mapped['user_id'] = userId;
        mapped['client_id'] = localClientId;
        mapped['cached_by_user_id'] = null;
        mapped['sync_status'] = SyncStatusContract.pendingSync;
        final sourceField = _text(remote['field_id']);
        if (sourceField.isNotEmpty) {
          mapped['field_id'] = fieldIds[sourceField] ?? mapped['field_id'];
        }
        await _occurrenceRepository.saveCopiedSharedOccurrence(
          Occurrence.fromMap(mapped),
        );
        final db2 = await _databaseHelper.database;
        await _rememberId(
          db2,
          userId,
          sourceId,
          'occurrence',
          sourceOccId,
          localOccId,
        );
      }
    }

    if (payload.shareReports) {
      for (final remote in payload.reports) {
        final sourceReportId = _text(remote['id']);
        if (sourceReportId.isEmpty) continue;
        final localReportId = _uuid.v4();
        try {
          final createdAt =
              DateTime.tryParse('${remote['created_at'] ?? ''}')?.toUtc() ??
              DateTime.now().toUtc();
          final updatedAt =
              DateTime.tryParse('${remote['updated_at'] ?? ''}')?.toUtc() ??
              createdAt;
          final titulo = (remote['titulo'] as String?)?.trim() ?? 'Relatório';
          await _relatorioRepository.saveCopiedSharedReport(
            RelatorioTecnico(
              id: localReportId,
              visitSessionId: (remote['visit_session_id'] as String?) ?? '',
              clientId: localClientId,
              agronomistId: userId,
              farmName: titulo,
              periodStart: createdAt,
              periodEnd: createdAt,
              status: RelatorioStatus.publicado,
              syncStatus: RelatorioSyncStatus.pending_sync,
              createdAt: createdAt,
              updatedAt: updatedAt,
              title: titulo,
              customNotes: (remote['descricao'] as String?) ?? '',
            ),
          );
        } catch (_) {
          continue;
        }
        final db2 = await _databaseHelper.database;
        await db2.insert('relatorios_v2', {
          'id': localReportId,
          'client_id': localClientId,
          'titulo': remote['titulo'] ?? 'Relatório',
          'descricao': remote['descricao'] ?? '',
          'created_at': remote['created_at'] ?? now,
          'updated_at': now,
          'created_by': userId,
          'sync_status': SyncStatusContract.pendingSync,
          'deleted_at': null,
          'visit_session_id': remote['visit_session_id'],
          'occurrence_ids': _remapOccurrenceIds(
            remote['occurrence_ids'],
            occurrenceIds,
          ),
          'user_id': userId,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await _rememberId(
          db2,
          userId,
          sourceId,
          'relatorio',
          sourceReportId,
          localReportId,
        );
      }
    }

    return localClientId;
  }

  @override
  Future<bool> alreadyMaterialized(String sourceClientId) async {
    return (await localClientIdForSource(sourceClientId)) != null;
  }

  @override
  Future<Set<String>> materializedSourceClientIds() async {
    final userId = _userId().trim();
    if (userId.isEmpty) return {};
    final db = await _databaseHelper.database;
    try {
      final rows = await db.query(
        DatabaseMigrationsV63.originTable,
        columns: ['source_client_id'],
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      return {
        for (final row in rows)
          if (_text(row['source_client_id']).isNotEmpty)
            _text(row['source_client_id']),
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<String?> localClientIdForSource(String sourceClientId) async {
    final userId = _userId().trim();
    final sourceId = sourceClientId.trim();
    if (userId.isEmpty || sourceId.isEmpty) return null;
    final db = await _databaseHelper.database;
    try {
      final rows = await db.query(
        DatabaseMigrationsV63.originTable,
        columns: ['local_client_id'],
        where: 'user_id = ? AND source_client_id = ?',
        whereArgs: [userId, sourceId],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      final localId = _text(rows.first['local_client_id']);
      return localId.isEmpty ? null : localId;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<SharedCadastroNotice?> noticeForLocalClient(
    String localClientId,
  ) async {
    final userId = _userId().trim();
    final id = localClientId.trim();
    if (userId.isEmpty || id.isEmpty) return null;
    final db = await _databaseHelper.database;
    try {
      final rows = await db.query(
        DatabaseMigrationsV63.originTable,
        where: 'user_id = ? AND local_client_id = ? AND notice_active = 1',
        whereArgs: [userId, id],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return SharedCadastroNotice(
        localClientId: id,
        sharedByName: rows.first['shared_by_name'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> markLeft(String sourceClientId) async {
    final userId = _userId().trim();
    final sourceId = sourceClientId.trim();
    if (userId.isEmpty || sourceId.isEmpty) return;
    final db = await _databaseHelper.database;
    try {
      await db.update(
        DatabaseMigrationsV63.originTable,
        {'notice_active': 0},
        where: 'user_id = ? AND source_client_id = ?',
        whereArgs: [userId, sourceId],
      );
    } catch (_) {}
  }

  Map<String, Object?> _clientRow(
    Map<String, dynamic> remote,
    String localId,
    String userId,
    String now,
  ) {
    final clean = Map<String, dynamic>.from(remote)
      ..removeWhere((key, _) => _perfilKeys.contains(key));
    return {
      'id': localId,
      'user_id': userId,
      'nome': _firstText(clean, const ['nome', 'name']) ?? 'Cliente',
      'documento': _firstText(clean, const ['documento', 'document']),
      'telefone': _firstText(clean, const ['telefone', 'phone']) ?? '',
      'email': _firstText(clean, const ['email']),
      'cidade': _firstText(clean, const ['cidade', 'city']) ?? '',
      'uf': _firstText(clean, const ['uf', 'state']) ?? '',
      'observacoes': _firstText(clean, const ['observacoes']),
      'foto_path': _firstText(clean, const ['foto_path']),
      'data_nascimento': clean['data_nascimento'],
      'cpf_cnpj': _firstText(clean, const [
        'cpf_cnpj',
        'documento',
        'document',
      ]),
      'area_total': clean['area_total'],
      'tipo_propriedade': clean['tipo_propriedade'],
      'sistema_irrigacao': clean['sistema_irrigacao'],
      'solo_tipo': clean['solo_tipo'],
      'regiao_agricola': clean['regiao_agricola'],
      'safra_atual': clean['safra_atual'],
      'usa_assistencia_tecnica': _asInt(clean['usa_assistencia_tecnica']),
      'tecnico_responsavel': clean['tecnico_responsavel'],
      'ativo': _asInt(clean['ativo']) ?? 1,
      'created_at': clean['created_at'] ?? now,
      'updated_at': now,
      'deleted_at': null,
      'sync_status': 1,
      'perfil_dominante': null,
      'perfil_secundario': null,
      'perfil_pontos_a': null,
      'perfil_pontos_b': null,
      'perfil_pontos_c': null,
      'perfil_pontos_d': null,
      'perfil_atualizado_em': null,
    };
  }

  Map<String, Object?> _farmRow(
    Map<String, dynamic> farm,
    String localId,
    String localClientId,
    String userId,
    String now,
  ) {
    return {
      'id': localId,
      'user_id': userId,
      'cliente_id': localClientId,
      'nome': _firstText(farm, const ['nome', 'name']) ?? 'Fazenda',
      'municipio': _firstText(farm, const ['municipio', 'city']) ?? '',
      'uf': _firstText(farm, const ['uf', 'state']) ?? '',
      'area_total': farm['area_total'] ?? farm['area_ha'] ?? 0,
      'created_at': farm['created_at'] ?? now,
      'updated_at': now,
      'deleted_at': null,
      'sync_status': 1,
    };
  }

  Map<String, Object?> _fieldRow(
    Map<String, dynamic> field,
    String localId,
    String localFarmId,
    String userId,
    String now,
  ) {
    return {
      'id': localId,
      'user_id': userId,
      'fazenda_id': localFarmId,
      'codigo': field['codigo'],
      'nome': _firstText(field, const ['nome', 'name']) ?? 'Talhão',
      'area_produtiva': field['area_produtiva'] ?? field['area_ha'] ?? 0,
      'bordadura_geo': field['bordadura_geo'] ?? field['geometry'],
      'centro_geo': field['centro_geo'],
      'created_at': field['created_at'] ?? now,
      'updated_at': now,
      'deleted_at': null,
      'sync_status': 1,
    };
  }

  Future<void> _insertDrawing(
    DatabaseExecutor txn,
    Map<String, dynamic> drawing, {
    required String userId,
    required String localClientId,
    required Map<String, String> farmIds,
    required String now,
    required String sourceClientId,
  }) async {
    final sourceDrawingId = _text(drawing['id']);
    if (sourceDrawingId.isEmpty) return;
    final props = _asMap(drawing['properties']);
    final geometry = drawing['geometry'] ?? drawing['geojson'];
    if (geometry == null) return;
    final localDrawingId = _uuid.v4();
    final sourceFarmId = _text(props['fazenda_id'] ?? drawing['fazenda_id']);
    final geojson = geometry is String ? geometry : jsonEncode(geometry);
    await txn.insert('drawings', {
      'id': localDrawingId,
      'user_id': userId,
      'nome':
          _firstText(props, const ['nome']) ??
          _firstText(drawing, const ['nome']) ??
          'Talhão',
      'tipo': props['tipo'] ?? drawing['tipo'] ?? 'talhao',
      'origem': props['origem'] ?? drawing['origem'] ?? 'desenhado',
      'status': props['status'] ?? drawing['status'] ?? 'finalizado',
      'geojson': geojson,
      'area_ha': props['area_ha'] ?? drawing['area_ha'],
      'autor_id': userId,
      'autor_tipo': props['autor_tipo'] ?? 'consultor',
      'cliente_id': localClientId,
      'fazenda_id': farmIds[sourceFarmId],
      'sync_status': SyncStatusContract.pendingSync,
      'versao': props['versao'] ?? 1,
      'subtipo': props['subtipo'] == 'vinculo_leitura'
          ? null
          : props['subtipo'],
      'raio_metros': props['raio_metros'],
      'cor': props['cor'],
      'created_at': drawing['created_at'] ?? now,
      'updated_at': now,
      'deleted_at': null,
      'ativo': 1,
      'cultura': props['cultura'],
      'material': props['material'],
      'safra': props['safra'],
      'data_plantio': props['data_plantio'],
      'data_emergencia': props['data_emergencia'],
      'ciclo_dias': props['ciclo_dias'],
    });
    await _rememberId(
      txn,
      userId,
      sourceClientId,
      'drawing',
      sourceDrawingId,
      localDrawingId,
    );
  }

  Future<void> _rememberId(
    DatabaseExecutor db,
    String userId,
    String sourceClientId,
    String kind,
    String sourceId,
    String localId,
  ) {
    return db.insert(
      DatabaseMigrationsV63.idMapTable,
      {
        'user_id': userId,
        'source_client_id': sourceClientId,
        'kind': kind,
        'source_id': sourceId,
        'local_id': localId,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  String _remapOccurrenceIds(Object? raw, Map<String, String> occurrenceIds) {
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return jsonEncode(const []);
      return jsonEncode([
        for (final item in decoded) occurrenceIds[_text(item)] ?? _text(item),
      ]);
    } catch (_) {
      return jsonEncode(const []);
    }
  }
}

String _text(Object? value) => value?.toString().trim() ?? '';

String? _firstText(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final text = _text(map[key]);
    if (text.isNotEmpty) return text;
  }
  return null;
}

int? _asInt(Object? value) {
  if (value == null) return null;
  if (value is bool) return value ? 1 : 0;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is String && value.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
  }
  return {};
}
