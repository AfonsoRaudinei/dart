import '../../../../core/infra/preferences_service.dart';
import '../../../../core/media/occurrence_photo_remote.dart';
import '../../../../core/utils/app_logger.dart';

/// Chaves já enviadas, guardadas no aparelho.
abstract class OccurrencePhotoUploadLedger {
  Set<String> load();

  Future<void> save(Set<String> keys);
}

class PreferencesOccurrencePhotoUploadLedger
    implements OccurrencePhotoUploadLedger {
  PreferencesOccurrencePhotoUploadLedger(this._preferences);

  final PreferencesService _preferences;

  static const _key = 'occurrence_photos_uploaded_v1';

  @override
  Set<String> load() => {...?_preferences.getStringList(_key)};

  @override
  Future<void> save(Set<String> keys) async {
    await _preferences.setStringList(_key, keys.toList(growable: false));
  }
}

/// Envia as fotos das ocorrências próprias que ainda não subiram, novas ou
/// antigas. [rows] são linhas da tabela local `occurrences`. ADR-070.
///
/// Devolve quantas fotos foram enviadas. Falha não muda a ocorrência: a foto
/// fica fora do registro e volta na próxima sincronização.
Future<int> uploadPendingOccurrencePhotos({
  required Iterable<Map<String, Object?>> rows,
  required String userId,
  required OccurrencePhotoRemote remote,
  required OccurrencePhotoUploadLedger ledger,
}) async {
  final uploaded = ledger.load();
  var sent = 0;
  var failures = 0;
  for (final row in rows) {
    if (row['deleted_at'] != null || row['cached_by_user_id'] != null) {
      continue;
    }
    final remoteId = (row['remote_id'] as String?)?.trim() ?? '';
    final occurrenceId = remoteId.isNotEmpty ? remoteId : row['id'] as String;
    final paths = occurrenceStoredPhotoPaths(
      row['photo_path'],
      row['fotos_categorias_json'],
    );
    for (final path in paths) {
      if (failures >= OccurrencePhotoRemote.maxConsecutiveFailures) {
        return sent;
      }
      final key = OccurrencePhotoRemote.objectPath(userId, occurrenceId, path);
      if (key == null || uploaded.contains(key)) continue;
      try {
        if (!await remote.uploadIfLocal(objectPath: key, storedPath: path)) {
          continue;
        }
        uploaded.add(key);
        // Grava a cada foto: fechar o app no meio não reenvia as anteriores.
        await ledger.save(uploaded);
        sent++;
        failures = 0;
      } catch (error) {
        failures++;
        AppLogger.warning(
          'Falha ao enviar foto da ocorrência $occurrenceId; fica pendente',
          tag: 'OccurrencePhoto',
          error: error,
        );
      }
    }
  }
  return sent;
}
