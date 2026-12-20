import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/utils/map_logger.dart';
import '../../../core/widgets/map/floating_map_pin.dart';
import '../../../modules/consultoria/occurrences/domain/occurrence.dart';
import '../../../modules/consultoria/occurrences/domain/occurrence_plantio_history.dart';
import '../../../modules/consultoria/occurrences/presentation/widgets/occurrence_category_icon.dart';

@immutable
class OccurrenceMarkerData {
  const OccurrenceMarkerData({
    required this.id,
    required this.occurrence,
    required this.position,
    required this.category,
    required this.urgency,
    required this.status,
    this.pinLegend,
  });

  final String id;
  final Occurrence occurrence;
  final LatLng position;
  final String? category;
  final String urgency;
  final String status;

  /// Legenda no mapa (ex.: nome do produtor em área visitada).
  final String? pinLegend;
}

class OccurrenceProjectionResult {
  const OccurrenceProjectionResult({
    required this.markers,
    required this.invalidCount,
    required this.duplicateCount,
  });

  final List<OccurrenceMarkerData> markers;
  final int invalidCount;
  final int duplicateCount;
}

/// Fonte única de projeção e renderização de pins de ocorrências no mapa.
class OccurrencePinGenerator {
  static const double pinSize = 40;

  /// Pino flutuante, respiro e nome, com folga para a fonte ampliada até
  /// [legendMaxTextScale].
  static const double legendMarkerHeight = 76;
  static const double legendMaxTextScale = 1.2;

  static OccurrenceProjectionResult projectOccurrences(
    List<Occurrence> occurrences, {
    Map<String, String> clientNameById = const {},
  }) {
    if (occurrences.isEmpty) {
      return const OccurrenceProjectionResult(
        markers: <OccurrenceMarkerData>[],
        invalidCount: 0,
        duplicateCount: 0,
      );
    }

    final projected = <OccurrenceMarkerData>[];
    final seenIds = HashSet<String>();
    var invalidCount = 0;
    var duplicateCount = 0;

    for (final occurrence in occurrences) {
      final position = _resolvePosition(occurrence);
      if (position == null) {
        invalidCount++;
        continue;
      }

      if (!seenIds.add(occurrence.id)) {
        duplicateCount++;
        continue;
      }

      projected.add(
        OccurrenceMarkerData(
          id: occurrence.id,
          occurrence: occurrence,
          position: position,
          category: occurrence.category,
          urgency: occurrence.type,
          status: occurrence.status ?? '',
          pinLegend: _pinLegendFor(occurrence, clientNameById),
        ),
      );
    }

    return OccurrenceProjectionResult(
      markers: List<OccurrenceMarkerData>.unmodifiable(
        _collapsePlantioMarkers(projected),
      ),
      invalidCount: invalidCount,
      duplicateCount: duplicateCount,
    );
  }

  /// Um pin de Plantio por talhão e safra, no ponto do registro mais recente.
  static List<OccurrenceMarkerData> _collapsePlantioMarkers(
    List<OccurrenceMarkerData> markers,
  ) {
    final kept = collapsePlantioMapOccurrences([
      for (final marker in markers) marker.occurrence,
    ]);
    final keptIds = {for (final occurrence in kept) occurrence.id};
    return [
      for (final marker in markers)
        if (keptIds.contains(marker.id)) marker,
    ];
  }

  static List<Marker> buildMarkers({
    required List<OccurrenceMarkerData> markerData,
    required void Function(Occurrence) onPinTap,
  }) {
    return markerData
        .map((data) {
          final legend = data.pinLegend?.trim();
          final hasLegend = legend != null && legend.isNotEmpty;
          final width = hasLegend ? _legendMarkerWidth(legend) : pinSize;
          final pinHeight = FloatingMapPin.heightFor(pinSize);
          final height = hasLegend ? legendMarkerHeight : pinHeight;
          // A sombra do pino fica sobre a coordenada; o nome, abaixo dela.
          final anchor = FloatingMapPin.heightAboveGround(pinHeight);
          return Marker(
            key: ValueKey('occ_${data.id}'),
            point: data.position,
            width: width,
            height: height,
            alignment: Alignment(0, 1 - 2 * anchor / height),
            rotate: true,
            child: GestureDetector(
              onTap: () => onPinTap(data.occurrence),
              child: OccurrenceMapPin(data: data),
            ),
          );
        })
        .toList(growable: false);
  }

  static String? _pinLegendFor(
    Occurrence occurrence,
    Map<String, String> clientNameById,
  ) {
    if (!isAreaVisitadaCategory(occurrence.category)) return null;
    final clientId = occurrence.clientId?.trim();
    if (clientId == null || clientId.isEmpty) return null;
    final name = clientNameById[clientId]?.trim();
    if (name == null || name.isEmpty) return null;
    return _truncateLegend(name);
  }

  @visibleForTesting
  static String truncateLegendForTest(String name) => _truncateLegend(name);

  static String _truncateLegend(String name) {
    const max = 24;
    if (name.length <= max) return name;
    return '${name.substring(0, max - 1)}…';
  }

  @visibleForTesting
  static double legendMarkerWidthForTest(String legend) =>
      _legendMarkerWidth(legend);

  static double _legendMarkerWidth(String legend) {
    final len = legend.length.clamp(4, 26);
    return (len * 6.5 + 36).clamp(72, 168);
  }

  static void logProjectionDropCounts({
    required int invalidCount,
    required int duplicateCount,
  }) {
    if (invalidCount > 0) {
      MapLogger.logEvent(
        'Occurrence pins descartados por coordenada inválida: $invalidCount',
      );
    }
    if (duplicateCount > 0) {
      MapLogger.logEvent(
        'Occurrence pins descartados por id duplicado: $duplicateCount',
      );
    }
  }

  static LatLng? _resolvePosition(Occurrence occurrence) {
    final coords = occurrence.getCoordinates();
    if (coords == null) return null;

    final latitude = coords['lat'];
    final longitude = coords['long'];
    if (!_isRenderableCoordinate(latitude, longitude)) {
      return null;
    }

    return LatLng(latitude!, longitude!);
  }

  static bool _isRenderableCoordinate(double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return false;
    if (!latitude.isFinite || !longitude.isFinite) return false;
    if (latitude.isNaN || longitude.isNaN) return false;
    if (latitude < -90 || latitude > 90) return false;
    if (longitude < -180 || longitude > 180) return false;
    return latitude != 0 || longitude != 0;
  }
}

class OccurrenceMapPin extends StatelessWidget {
  const OccurrenceMapPin({super.key, required this.data});

  final OccurrenceMarkerData data;

  static Color _colorForCategory(String? category) {
    return OccurrenceCategory.fromString(category).markerColor;
  }

  static Color _colorForUrgency(String? type) {
    switch ((type ?? '').toLowerCase()) {
      case 'alta':
        return const Color(0xFFFF3B30);
      case 'baixa':
        return const Color(0xFF8E8E93);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoryColor = _colorForCategory(data.category);
    final urgencyColor = _colorForUrgency(data.urgency);
    final isDraft = data.status == 'draft';
    final pendingLink = data.occurrence.pendingClientLink;
    final legend = data.pinLegend?.trim();
    final hasLegend = legend != null && legend.isNotEmpty;
    final opacity = isDraft ? 0.65 : 1.0;

    final pin = SizedBox(
      width: OccurrencePinGenerator.pinSize,
      height: OccurrencePinGenerator.pinSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: OccurrencePinGenerator.pinSize,
            height: OccurrencePinGenerator.pinSize,
            decoration: BoxDecoration(
              color: categoryColor.withValues(alpha: opacity),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: opacity),
                width: 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.30),
                  blurRadius: 10,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 3,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: OccurrenceCategoryIcon(
                category: data.category,
                size: 18,
                color: Colors.white.withValues(alpha: opacity),
              ),
            ),
          ),
          if (pendingLink)
            Positioned(
              bottom: -2,
              left: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF9500),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white, width: 1),
                ),
                child: const Text(
                  '!',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    height: 1,
                  ),
                ),
              ),
            )
          else
            Positioned(
              top: -1,
              right: -1,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: urgencyColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );

    final floating = SizedBox(
      width: OccurrencePinGenerator.pinSize,
      height: FloatingMapPin.heightFor(OccurrencePinGenerator.pinSize),
      child: FloatingMapPin(
        bodyHeight: OccurrencePinGenerator.pinSize,
        seed: data.position,
        child: pin,
      ),
    );

    if (!hasLegend) return floating;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        floating,
        const SizedBox(height: 2),
        Material(
          elevation: 2,
          shadowColor: Colors.black26,
          borderRadius: BorderRadius.circular(6),
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text(
              legend,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: MediaQuery.textScalerOf(context).clamp(
                maxScaleFactor: OccurrencePinGenerator.legendMaxTextScale,
              ),
              style: const TextStyle(
                color: Color(0xFF1C1C1E),
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
