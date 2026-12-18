import 'dart:convert';

import 'package:soloforte_app/core/contracts/i_drawing_owned_copy_writer.dart';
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
    IDrawingOwnedCopyWriter? drawingCopyWriter,
    Uuid? uuid,
    String Function()? userId,
  }) : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
       _occurrenceRepository = occurrenceRepository ?? OccurrenceRepository(),
       _relatorioRepository = relatorioRepository ?? RelatorioRepositoryImpl(),
       _drawingCopyWriter = drawingCopyWriter,
       _uuid = uuid ?? const Uuid(),
       _userId = userId ?? LocalSessionIdentity.resolveUserId;

  final DatabaseHelper _databaseHelper;
  final OccurrenceRepository _occurrenceRepository;
  final RelatorioRepositoryImpl _relatorioRepository;
  final IDrawingOwnedCopyWriter? _drawingCopyWriter;
  final Uuid _uuid;
  final String Function() _userId;

  @override
  Future<String?> materialize(SharedConsultantCadastroPayload payload) async {
    final userId = payload.receiverUserId.trim().isNotEmpty
        ? payload.receiverUserId.trim()
        : _userId().trim();
    final sourceId = payload.sourceClientId.trim();
    if (userId.isEmpty || sourceId.isEmpty) return null;

    final db = await _databaseHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    var localClientId =
        await localClientIdForSource(sourceId) ??
        await _mappedLocalId(db, userId, sourceId, 'client', sourceId);

    if (localClientId == null) {
      localClientId = _uuid.v4();
      await db.transaction((txn) async {
        await txn.insert(
          'clients',
          _clientRow(payload.client, localClientId!, userId, now),
        );
        await _rememberId(
          txn,
          userId,
          sourceId,
          'client',
          sourceId,
          localClientId,
        );
      });
    }

    final farmIds = await _idsOfKind(db, userId, sourceId, 'farm');
    final fieldIds = await _idsOfKind(db, userId, sourceId, 'field');
    final culturaIds = await _idsOfKind(db, userId, sourceId, 'cultura');
    final drawingIds = await _idsOfKind(db, userId, sourceId, 'drawing');
    final occurrenceIds = await _idsOfKind(db, userId, sourceId, 'occurrence');
    final reportIds = await _idsOfKind(db, userId, sourceId, 'relatorio');

    await db.transaction((txn) async {
      if (payload.shareFarms || payload.shareFields) {
        for (final farm in payload.farms) {
          final sourceFarmId = _text(farm['id']);
          if (sourceFarmId.isEmpty || farmIds.containsKey(sourceFarmId)) {
            continue;
          }
          final localFarmId = _uuid.v4();
          farmIds[sourceFarmId] = localFarmId;
          await txn.insert(
            'farms',
            _farmRow(farm, localFarmId, localClientId!, userId, now),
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
          if (sourceFieldId.isEmpty ||
              localFarmId == null ||
              fieldIds.containsKey(sourceFieldId)) {
            continue;
          }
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
      }
      if (payload.shareFarms || payload.shareFields) {
        for (final cultura in payload.culturas) {
          final sourceCulturaId = _text(cultura['id']);
          if (sourceCulturaId.isEmpty ||
              culturaIds.containsKey(sourceCulturaId)) {
            continue;
          }
          final localCulturaId = _uuid.v4();
          culturaIds[sourceCulturaId] = localCulturaId;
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
    });

    if (payload.shareFields) {
      final drawingWriter = _drawingCopyWriter;
      if (payload.drawings.isNotEmpty && drawingWriter == null) {
        throw StateError('Cópia de talhão exige o contrato do drawing.');
      }
      for (final drawing in payload.drawings) {
        final sourceDrawingId = _text(drawing['id']);
        if (sourceDrawingId.isEmpty ||
            drawingIds.containsKey(sourceDrawingId)) {
          continue;
        }
        final localDrawingId = _uuid.v4();
        final props = drawing['properties'];
        final sourceFarmId = props is Map
            ? _text(props['fazenda_id'] ?? drawing['fazenda_id'])
            : _text(drawing['fazenda_id']);
        final copied = await drawingWriter!.insertOwnedSharedCopy(
          sourceDrawing: drawing,
          localDrawingId: localDrawingId,
          localClientId: localClientId,
          localFarmId: farmIds[sourceFarmId],
          userId: userId,
        );
        if (copied == null || copied.isEmpty) {
          throw StateError('Não deu para copiar o talhão compartilhado.');
        }
        drawingIds[sourceDrawingId] = copied;
        await _rememberId(
          db,
          userId,
          sourceId,
          'drawing',
          sourceDrawingId,
          copied,
        );
      }
    }

    if (payload.shareOccurrences) {
      for (final remote in payload.occurrences) {
        final sourceOccId = _text(remote['id']);
        if (sourceOccId.isEmpty || occurrenceIds.containsKey(sourceOccId)) {
          continue;
        }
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
        await _rememberId(
          db,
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
        if (sourceReportId.isEmpty || reportIds.containsKey(sourceReportId)) {
          continue;
        }
        final localReportId = _uuid.v4();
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
        await db.insert('relatorios_v2', {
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
        reportIds[sourceReportId] = localReportId;
        await _rememberId(
          db,
          userId,
          sourceId,
          'relatorio',
          sourceReportId,
          localReportId,
        );
      }
    }

    if (await localClientIdForSource(sourceId) == null) {
      await db.insert(DatabaseMigrationsV63.originTable, {
        'user_id': userId,
        'source_client_id': sourceId,
        'local_client_id': localClientId,
        'source_consultor_user_id': payload.sourceConsultorUserId,
        'shared_by_name': payload.sharedByName,
        'link_id': payload.linkId,
        'notice_active': 1,
        'created_at': now,
      });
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

  Future<Map<String, String>> _idsOfKind(
    DatabaseExecutor db,
    String userId,
    String sourceClientId,
    String kind,
  ) async {
    final rows = await db.query(
      DatabaseMigrationsV63.idMapTable,
      columns: ['source_id', 'local_id'],
      where: 'user_id = ? AND source_client_id = ? AND kind = ?',
      whereArgs: [userId, sourceClientId, kind],
    );
    return {
      for (final row in rows)
        if (_text(row['source_id']).isNotEmpty &&
            _text(row['local_id']).isNotEmpty)
          _text(row['source_id']): _text(row['local_id']),
    };
  }

  Future<String?> _mappedLocalId(
    DatabaseExecutor db,
    String userId,
    String sourceClientId,
    String kind,
    String sourceId,
  ) async {
    final rows = await db.query(
      DatabaseMigrationsV63.idMapTable,
      columns: ['local_id'],
      where:
          'user_id = ? AND source_client_id = ? AND kind = ? AND source_id = ?',
      whereArgs: [userId, sourceClientId, kind, sourceId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final localId = _text(rows.first['local_id']);
    return localId.isEmpty ? null : localId;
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
