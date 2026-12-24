import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// `ndvi_cache` como a v64 deixava (V27 + colunas da V45).
Future<void> createNdviCacheV64(Database db) async {
  await db.execute('''
    CREATE TABLE ndvi_cache (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL DEFAULT '',
      field_id TEXT NOT NULL,
      image_date TEXT NOT NULL,
      ndvi_min REAL NOT NULL DEFAULT 0.0,
      ndvi_max REAL NOT NULL DEFAULT 0.0,
      ndvi_mean REAL NOT NULL DEFAULT 0.0,
      image_url TEXT,
      local_path TEXT,
      source TEXT NOT NULL,
      fetched_at TEXT NOT NULL,
      sync_status INTEGER NOT NULL DEFAULT 0,
      cloud_coverage REAL,
      sentinel_degraded_reason TEXT,
      UNIQUE(field_id, image_date)
    )
  ''');
  await db.execute('CREATE INDEX idx_ndvi_cache_field ON ndvi_cache(field_id)');
}

Map<String, Object?> _row(String id, String day) => {
  'id': id,
  'user_id': 'u1',
  'field_id': 'f1',
  'image_date': day,
  'local_path': '/docs/ndvi/$id.png',
  'source': 'sentinel',
  'fetched_at': day,
};

/// Na v64 a data era única por talhão: cada índice fica num dia.
final ndviV64Rows = [
  _row('f1_2026-12-01', '2026-12-01'),
  _row('f1_2026-12-02_ndre', '2026-12-02'),
  _row('f1_2026-12-03_ndmi', '2026-12-03'),
];

/// Índices criados pelo app em `ndvi_cache`.
Future<List<String>> ndviIndexes(Database db) async {
  final rows = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'index' "
    "AND tbl_name = 'ndvi_cache' AND name LIKE 'idx_%' ORDER BY name",
  );
  return [for (final row in rows) row['name']! as String];
}
