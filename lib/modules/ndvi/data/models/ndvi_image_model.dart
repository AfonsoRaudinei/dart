import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';

class NdviImageModel {
  final String id;
  final String fieldId;
  final String imageDate;
  final double ndviMin;
  final double ndviMax;
  final double ndviMean;
  final String? imageUrl;
  final String? localPath;
  final String source;
  final String fetchedAt;
  final int syncStatus;
  final double? cloudCoverage;
  final String? sentinelDegradedReason;
  final NdviSpectralIndex spectralIndex;

  const NdviImageModel({
    required this.id,
    required this.fieldId,
    required this.imageDate,
    required this.ndviMin,
    required this.ndviMax,
    required this.ndviMean,
    required this.source,
    required this.fetchedAt,
    required this.syncStatus,
    this.imageUrl,
    this.localPath,
    this.cloudCoverage,
    this.sentinelDegradedReason,
    this.spectralIndex = NdviSpectralIndex.ndvi,
  });

  factory NdviImageModel.fromMap(Map<String, dynamic> map) {
    return NdviImageModel(
      id: map['id'] as String,
      fieldId: map['field_id'] as String,
      imageDate: ndviNormalizeImageDateStorage(
        map['image_date'] as String,
      ),
      ndviMin: (map['ndvi_min'] as num?)?.toDouble() ?? 0.0,
      ndviMax: (map['ndvi_max'] as num?)?.toDouble() ?? 0.0,
      ndviMean: (map['ndvi_mean'] as num?)?.toDouble() ?? 0.0,
      imageUrl: map['image_url'] as String?,
      localPath: map['local_path'] as String?,
      source: map['source'] as String,
      fetchedAt: map['fetched_at'] as String,
      syncStatus: map['sync_status'] as int? ?? 0,
      cloudCoverage: (map['cloud_coverage'] as num?)?.toDouble(),
      sentinelDegradedReason: map['sentinel_degraded_reason'] as String?,
      spectralIndex: NdviSpectralIndex.fromWire(
        map['spectral_index'] as String?,
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'field_id': fieldId,
      'image_date': imageDate,
      'ndvi_min': ndviMin,
      'ndvi_max': ndviMax,
      'ndvi_mean': ndviMean,
      'image_url': imageUrl,
      'local_path': localPath,
      'source': source,
      'fetched_at': fetchedAt,
      'sync_status': syncStatus,
      if (cloudCoverage != null) 'cloud_coverage': cloudCoverage,
      if (sentinelDegradedReason != null)
        'sentinel_degraded_reason': sentinelDegradedReason,
      'spectral_index': spectralIndex.wire,
    };
  }

  NdviImage toEntity() {
    return NdviImage(
      id: id,
      fieldId: fieldId,
      imageDate: ndviParseCivilImageDate(imageDate),
      spectralIndex: spectralIndex,
      ndviMin: ndviMin,
      ndviMax: ndviMax,
      ndviMean: ndviMean,
      imageUrl: imageUrl,
      localPath: localPath,
      source: source,
      fetchedAt: DateTime.parse(fetchedAt),
      syncStatus: syncStatus,
      cloudCoverage: cloudCoverage,
      sentinelDegradedReason: sentinelDegradedReason,
    );
  }

  factory NdviImageModel.fromEntity(NdviImage entity) {
    return NdviImageModel(
      id: entity.id,
      fieldId: entity.fieldId,
      imageDate: ndviImageDateKey(entity.imageDate),
      ndviMin: entity.ndviMin,
      ndviMax: entity.ndviMax,
      ndviMean: entity.ndviMean,
      imageUrl: entity.imageUrl,
      localPath: entity.localPath,
      source: entity.source,
      fetchedAt: entity.fetchedAt.toIso8601String(),
      syncStatus: entity.syncStatus,
      cloudCoverage: entity.cloudCoverage,
      sentinelDegradedReason: entity.sentinelDegradedReason,
      spectralIndex: entity.spectralIndex,
    );
  }
}
