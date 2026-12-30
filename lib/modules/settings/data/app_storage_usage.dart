import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../core/utils/app_logger.dart';

/// Mede e limpa o espaço em disco usado pelo app (Documents e cache
/// temporário). Separado de [SettingsRepository] para não crescer um God
/// Object (REGRA 3 do `arch_check.sh`, limite de 900 linhas por arquivo).
class AppStorageUsage {
  const AppStorageUsage();

  Future<Map<String, String>> getStorageUsage() async {
    // Placeholder - real implementation would measure directories
    final appDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();

    // Simple recursive size calc
    final dataSize = await _getDirSize(appDir);
    final cacheSize = await _getDirSize(tempDir);

    return {
      'mapas': '0 MB', // Placeholder for now or check flutter_map cache
      'dados': _formatSize(dataSize),
      'cache': _formatSize(cacheSize),
    };
  }

  /// Só o diretório temporário. Mapas em Documents/offline_tiles ficam até exclusão manual.
  Future<void> clearCache() async {
    final tempDir = await getTemporaryDirectory();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }

  Future<int> _getDirSize(Directory dir) async {
    int total = 0;
    try {
      if (await dir.exists()) {
        await for (var entity in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File) {
            total += await entity.length();
          }
        }
      }
    } catch (e) {
      AppLogger.warning(
        'Erro ao calcular espaço usado em disco',
        tag: 'Settings',
        error: e,
      );
    }
    return total;
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
