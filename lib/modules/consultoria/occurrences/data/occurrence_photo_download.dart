import '../../../../core/media/occurrence_photo_remote.dart';
import '../domain/occurrence.dart';
import '../domain/occurrence_photo_paths.dart';

/// Baixa as fotos que faltam neste aparelho. Devolve quantas chegaram.
Future<int> downloadPhotosOfOccurrence(Occurrence occurrence) {
  final remoteId = occurrence.remoteId?.trim() ?? '';
  return downloadOccurrencePhotos(
    ownerUserId: occurrence.ownerUserId?.trim() ?? '',
    occurrenceId: remoteId.isNotEmpty ? remoteId : occurrence.id,
    storedPaths: allPhotoPaths(occurrence),
  );
}
