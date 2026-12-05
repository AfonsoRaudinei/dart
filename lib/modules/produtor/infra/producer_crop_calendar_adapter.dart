import 'package:sqflite/sqflite.dart';

import '../../../core/contracts/i_drawing_field_writer.dart';
import '../../../core/contracts/i_producer_crop_calendar.dart';
import '../../../core/session/local_session_identity.dart';
import '../data/producer_field_planting_store.dart';

/// Lê o plantio do talhão do mapa. Grava no desenho quando o talhão é próprio
/// e no registro do produtor quando é do consultor (ADR-074).
///
/// Não importa `drawing/` nem `consultoria/`. A escrita passa por
/// [IDrawingFieldWriter]. ADR-062.
class ProducerCropCalendarAdapter implements IProducerCropCalendar {
  ProducerCropCalendarAdapter({
    required Future<Database> Function() openDatabase,
    required IDrawingFieldWriter fieldWriter,
    String Function()? resolveUserId,
  }) : _openDatabase = openDatabase,
       _fieldWriter = fieldWriter,
       _producerStore = ProducerFieldPlantingStore(openDatabase),
       _resolveUserId = resolveUserId ?? LocalSessionIdentity.resolveUserId;

  final Future<Database> Function() _openDatabase;
  final IDrawingFieldWriter _fieldWriter;
  final String Function() _resolveUserId;
  final ProducerFieldPlantingStore _producerStore;

  @override
  Future<List<ProducerCropPlanting>> listForProducer() async {
    final userId = _resolveUserId().trim();
    if (userId.isEmpty) return const [];

    final db = await _openDatabase();
    final rows = await db.query(
      'drawings',
      columns: const [
        'id',
        'nome',
        'fazenda_id',
        'cliente_id',
        'cultura',
        'safra',
        'data_plantio',
        'data_emergencia',
        'ciclo_dias',
        'material',
      ],
      where: 'user_id = ? AND deleted_at IS NULL AND ativo = 1 AND tipo = ?',
      whereArgs: [userId, 'talhao'],
      orderBy: 'nome COLLATE NOCASE',
    );

    final farmNames = await _farmNames(
      db,
      rows.map((row) => row['fazenda_id'] as String?).whereType<String>(),
    );
    final ownClientIds = await _ownClientIds(db, userId);

    final informed = await _producerStore.forUser(userId);

    return rows
        .map((row) {
          final fieldId = row['id'] as String?;
          if (fieldId == null || fieldId.isEmpty) return null;
          final farmId = _blankToNull(row['fazenda_id'] as String?);
          final name = (row['nome'] as String?)?.trim();
          final own = plantingIsOwn(
            userId: userId,
            clienteId: row['cliente_id'] as String?,
            ownClientIds: ownClientIds,
          );
          final mine = own ? null : informed[producerPlantingFieldKey(fieldId)];
          // O que o consultor preencheu vale; o produtor completa o resto.
          final material = _blankToNull(row['material'] as String?);
          final dataPlantio = _blankToNull(row['data_plantio'] as String?);
          final ciclo = _cicloDias(row['ciclo_dias']);
          return ProducerCropPlanting(
            fieldId: fieldId,
            fieldName: name == null || name.isEmpty ? 'Talhão' : name,
            farmId: farmId,
            farmName: farmId == null ? '' : (farmNames[farmId] ?? ''),
            material: material ?? mine?.cultivar,
            cultura: _blankToNull(row['cultura'] as String?),
            safra: _blankToNull(row['safra'] as String?),
            dataPlantio: dataPlantio ?? mine?.dataPlantio,
            dataEmergencia: _blankToNull(row['data_emergencia'] as String?),
            cicloDias: ciclo ?? mine?.cicloDias,
            canEdit: own,
            plantioEditable: own || dataPlantio == null,
            cicloEditable: own || ciclo == null,
            cultivarEditable: own || material == null,
            informedByProducer:
                (material == null && mine?.cultivar != null) ||
                (dataPlantio == null && mine?.dataPlantio != null) ||
                (ciclo == null && mine?.cicloDias != null),
          );
        })
        .whereType<ProducerCropPlanting>()
        .toList(growable: false);
  }

  @override
  Future<void> savePlanting({
    required String fieldId,
    String? dataPlantio,
    String? dataEmergencia,
    String? cicloDias,
    String? material,
  }) async {
    final userId = _resolveUserId().trim();
    if (userId.isEmpty) {
      throw StateError('Usuário não autenticado.');
    }
    final id = fieldId.trim();
    if (id.isEmpty) {
      throw StateError('Talhão não informado.');
    }

    final ciclo = cicloDias?.trim() ?? '';
    if (ciclo.isNotEmpty) {
      final days = int.tryParse(ciclo);
      if (days == null ||
          days < producerCicloMinDias ||
          days > producerCicloMaxDias) {
        throw StateError(
          'Ciclo deve ficar entre $producerCicloMinDias e '
          '$producerCicloMaxDias dias.',
        );
      }
    }

    final db = await _openDatabase();
    final rows = await db.query(
      'drawings',
      columns: const ['cliente_id', 'data_plantio', 'ciclo_dias', 'material'],
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL AND ativo = 1',
      whereArgs: [id, userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Talhão não encontrado.');
    }
    final ownClientIds = await _ownClientIds(db, userId);
    if (!plantingIsOwn(
      userId: userId,
      clienteId: rows.first['cliente_id'] as String?,
      ownClientIds: ownClientIds,
    )) {
      final row = rows.first;
      final filledByConsultant =
          (dataPlantio != null &&
              _blankToNull(row['data_plantio'] as String?) != null) ||
          (cicloDias != null && _cicloDias(row['ciclo_dias']) != null) ||
          (material != null &&
              _blankToNull(row['material'] as String?) != null);
      if (filledByConsultant || dataEmergencia != null) {
        throw StateError('Esse dado foi preenchido pelo seu consultor.');
      }
      await _producerStore.save(
        userId: userId,
        fieldId: producerPlantingFieldKey(id),
        dataPlantio: dataPlantio,
        cultivar: material,
        cicloDias: cicloDias,
      );
      return;
    }

    await _fieldWriter.updateFieldMetadata(
      fieldId: id,
      dataPlantio: dataPlantio?.trim(),
      dataEmergencia: dataEmergencia?.trim(),
      cicloDias: cicloDias?.trim(),
      material: material?.trim(),
    );
  }

  Future<Map<String, String>> _farmNames(
    Database db,
    Iterable<String> farmIds,
  ) async {
    final ids = farmIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (ids.isEmpty) return const {};

    final placeholders = List.filled(ids.length, '?').join(', ');
    final rows = await db.query(
      'farms',
      columns: const ['id', 'nome'],
      where: 'id IN ($placeholders) AND deleted_at IS NULL',
      whereArgs: ids,
    );
    final names = <String, String>{};
    for (final row in rows) {
      final id = row['id'] as String?;
      final name = (row['nome'] as String?)?.trim();
      if (id == null || id.isEmpty || name == null || name.isEmpty) continue;
      names[id] = name;
    }
    return names;
  }

  Future<Set<String>> _ownClientIds(Database db, String userId) async {
    final rows = await db.query(
      'clients',
      columns: const ['id'],
      where:
          'user_id = ? AND deleted_at IS NULL AND (id = ? OR observacoes = ?)',
      whereArgs: [userId, userId, ownProducerClientObservation],
    );
    return rows
        .map((row) => (row['id'] as String?)?.trim() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
  }
}

/// Marca do cadastro criado para a propriedade do produtor.
const ownProducerClientObservation = 'Cadastro próprio do produtor';

/// Talhão próprio: sem cliente, cliente da sessão, ou cadastro próprio.
bool plantingIsOwn({
  required String userId,
  required String? clienteId,
  Set<String> ownClientIds = const {},
}) {
  final client = clienteId?.trim() ?? '';
  if (client.isEmpty || client == userId) return true;
  return ownClientIds.contains(client);
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

int? _cicloDias(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}
