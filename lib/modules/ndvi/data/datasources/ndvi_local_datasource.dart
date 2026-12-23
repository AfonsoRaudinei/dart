import 'package:sqflite/sqflite.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_image_path_resolver.dart';
import 'package:soloforte_app/modules/ndvi/data/models/ndvi_image_model.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';

class NdviLocalDatasource {
  static const _table = 'ndvi_cache';

  Future<Database> get _db async => DatabaseHelper.instance.database;

  String get _userId => LocalSessionIdentity.resolveUserId();

  Future<NdviImageModel> _fromRow(Map<String, Object?> row) async {
    final stored = row['local_path'] as String?;
    if (stored == null || stored.isEmpty) return NdviImageModel.fromMap(row);
    return NdviImageModel.fromMap({
      ...row,
      'local_path': await resolveNdviImagePath(stored),
    });
  }

  Future<NdviImageModel?> getLatest(
    String fieldId, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final userId = _userId;
    if (userId.isEmpty) return null;

    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'field_id = ? AND user_id = ? AND spectral_index = ?',
      whereArgs: [fieldId, userId, spectralIndex.wire],
      orderBy: 'image_date DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<NdviImageModel?> getByFieldIdAndDate(
    String fieldId,
    String imageDate, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final userId = _userId;
    if (userId.isEmpty) return null;

    final db = await _db;
    final dateKey = imageDate.length >= 10
        ? imageDate.substring(0, 10)
        : imageDate;
    final rows = await db.query(
      _table,
      where:
          'field_id = ? AND user_id = ? AND spectral_index = ? AND '
          '(image_date = ? OR image_date LIKE ?)',
      whereArgs: [fieldId, userId, spectralIndex.wire, dateKey, '$dateKey%'],
    );
    if (rows.isEmpty) return null;

    NdviImageModel? exact;
    NdviImageModel? bestLegacy;
    for (final row in rows) {
      final model = await _fromRow(row);
      final civilKey = ndviImageDateKey(ndviParseCivilImageDate(model.imageDate));
      if (civilKey == dateKey) {
        exact ??= model;
        if (model.source != 'unavailable' &&
            ((model.localPath?.isNotEmpty ?? false) ||
                (model.imageUrl?.isNotEmpty ?? false))) {
          return model;
        }
        continue;
      }
      if (model.source != 'unavailable' &&
          ((model.localPath?.isNotEmpty ?? false) ||
              (model.imageUrl?.isNotEmpty ?? false))) {
        bestLegacy = model;
      }
    }
    return exact ?? bestLegacy ?? await _fromRow(rows.first);
  }

  Future<List<NdviImageModel>> getAll(
    String fieldId, {
    NdviSpectralIndex? spectralIndex,
  }) async {
    final userId = _userId;
    if (userId.isEmpty) return const [];

    final db = await _db;
    final rows = spectralIndex == null
        ? await db.query(
            _table,
            where: 'field_id = ? AND user_id = ?',
            whereArgs: [fieldId, userId],
            orderBy: 'image_date DESC',
          )
        : await db.query(
            _table,
            where: 'field_id = ? AND user_id = ? AND spectral_index = ?',
            whereArgs: [fieldId, userId, spectralIndex.wire],
            orderBy: 'image_date DESC',
          );
    return [for (final row in rows) await _fromRow(row)];
  }

  Future<void> save(NdviImage image) async {
    final userId = _userId;
    if (userId.isEmpty) return;

    final db = await _db;
    final model = NdviImageModel.fromEntity(image);
    final map = model.toMap()..['user_id'] = userId;
    await db.insert(
      _table,
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> replaceSpectralIndexRows(
    String fieldId,
    NdviSpectralIndex spectralIndex,
    List<NdviImage> images,
  ) async {
    final userId = _userId;
    if (userId.isEmpty) return;

    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        _table,
        where: 'field_id = ? AND user_id = ? AND spectral_index = ?',
        whereArgs: [fieldId, userId, spectralIndex.wire],
      );
      for (final image in images) {
        await txn.insert(
          _table,
          NdviImageModel.fromEntity(image).toMap()..['user_id'] = userId,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> replaceAll(String fieldId, List<NdviImage> images) async {
    final userId = _userId;
    if (userId.isEmpty) return;

    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        _table,
        where: 'field_id = ? AND user_id = ?',
        whereArgs: [fieldId, userId],
      );
      for (final image in images) {
        await txn.insert(
          _table,
          NdviImageModel.fromEntity(image).toMap()..['user_id'] = userId,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> retargetFieldId(String fromFieldId, String toFieldId) async {
    if (fromFieldId.isEmpty ||
        toFieldId.isEmpty ||
        fromFieldId == toFieldId) {
      return;
    }
    final userId = _userId;
    if (userId.isEmpty) return;

    final db = await _db;
    final batch = db.batch();
    final rows = await db.query(
      _table,
      where: 'field_id = ? AND user_id = ?',
      whereArgs: [fromFieldId, userId],
    );
    for (final row in rows) {
      final imageDate = row['image_date'] as String? ?? '';
      final dateKey = imageDate.length >= 10
          ? imageDate.substring(0, 10)
          : imageDate;
      final spectralWire =
          row['spectral_index'] as String? ?? NdviSpectralIndex.ndvi.wire;
      final spectralIndex = NdviSpectralIndex.fromWire(spectralWire);
      final destExists = await db.query(
        _table,
        columns: ['id'],
        where:
            'field_id = ? AND user_id = ? AND substr(image_date, 1, 10) = ? '
            'AND spectral_index = ?',
        whereArgs: [toFieldId, userId, dateKey, spectralWire],
        limit: 1,
      );
      batch.delete(
        _table,
        where: 'field_id = ? AND user_id = ? AND id = ?',
        whereArgs: [fromFieldId, userId, row['id']],
      );
      if (destExists.isNotEmpty) continue;

      final newId = row['id'] as String? ?? '';
      final rewrittenId = newId.replaceFirst(fromFieldId, toFieldId);

      final map = Map<String, Object?>.from(row)
        ..['field_id'] = toFieldId
        ..['id'] = rewrittenId.isEmpty
            ? '${toFieldId}_$dateKey${spectralIndex == NdviSpectralIndex.ndvi ? '' : '_${spectralIndex.wire}'}'
            : rewrittenId;
      batch.insert(
        _table,
        map,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteAll(String fieldId) async {
    final userId = _userId;
    if (userId.isEmpty) return;

    final db = await _db;
    await db.delete(
      _table,
      where: 'field_id = ? AND user_id = ?',
      whereArgs: [fieldId, userId],
    );
  }
}