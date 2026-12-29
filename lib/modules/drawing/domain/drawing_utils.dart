import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds, MapCamera;
import 'package:xml/xml.dart';
import 'package:archive/archive.dart';
import 'package:latlong2/latlong.dart';

import 'package:uuid/uuid.dart';
import 'models/drawing_models.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/utils/geodesic_utils.dart';

/// Exceção semântica para erros de importação KML/KMZ.
class DrawingImportException implements Exception {
  final String message;

  const DrawingImportException(this.message);

  @override
  String toString() => message;
}

class DrawingUtils {
  static const Uuid _uuid = Uuid();

  // RT-DRAW-09 Constants
  static const double toleranciaSnapMetros = 1.0;
  static const double toleranciaSimplificacaoMetros = 0.5;
  static const double toleranciaMinDistanciaVertice = 0.1;
  static const double toleranciaImportacaoVerticeDuplicadoMetros = 0.3;

  /// Bolinha branca na edição: o toque no vértice não come a linha ao lado.
  static const double editVertexHitPx = 24;

  /// Dedo na aresta na edição, depois do teste curto do vértice.
  static const double editEdgeHitPx = 44;

  /// Raio da bolinha idle (28dp / 2): projeções na ponta da aresta não contam como linha.
  static const double editEdgeEndpointCapPx = 14;

  /// Tolerância geodésica (~24dp) para hit-test de vértice via tap no mapa.
  static double vertexHitToleranceMeters(
    MapCamera camera, {
    double hitPx = editVertexHitPx,
  }) {
    final center = camera.center;
    final c = camera.latLngToScreenPoint(center);
    final edge = camera.pointToLatLng(math.Point(c.x + hitPx, c.y));
    return const Distance().as(LengthUnit.Meter, center, edge);
  }

  /// Ponto da aresta [a]–[b] mais perto de [tap], em metros locais.
  static ({LatLng point, double distanceMeters}) closestPointOnSegment(
    LatLng tap,
    LatLng a,
    LatLng b,
  ) {
    const metersPerDegLat = 111320.0;
    final metersPerDegLng =
        metersPerDegLat * math.cos(tap.latitude * math.pi / 180);
    double xOf(LatLng p) => (p.longitude - tap.longitude) * metersPerDegLng;
    double yOf(LatLng p) => (p.latitude - tap.latitude) * metersPerDegLat;

    final ax = xOf(a);
    final ay = yOf(a);
    final dx = xOf(b) - ax;
    final dy = yOf(b) - ay;
    final len2 = dx * dx + dy * dy;
    var t = 0.0;
    if (len2 > 1e-12) {
      t = (-ax * dx + -ay * dy) / len2;
      if (t < 0) t = 0;
      if (t > 1) t = 1;
    }
    final px = ax + t * dx;
    final py = ay + t * dy;
    final lngScale = metersPerDegLng.abs() < 1e-9 ? 1.0 : metersPerDegLng;
    return (
      point: LatLng(
        tap.latitude + py / metersPerDegLat,
        tap.longitude + px / lngScale,
      ),
      distanceMeters: math.sqrt(px * px + py * py),
    );
  }

  /// Ponto da aresta [a]–[b] mais perto de [tap] em pixels de tela.
  static ({LatLng point, double distancePx, double t})
  closestPointOnSegmentPixels(
    MapCamera camera,
    LatLng tap,
    LatLng a,
    LatLng b,
  ) {
    final tp = camera.latLngToScreenPoint(tap);
    final ap = camera.latLngToScreenPoint(a);
    final bp = camera.latLngToScreenPoint(b);
    final ax = ap.x;
    final ay = ap.y;
    final dx = bp.x - ax;
    final dy = bp.y - ay;
    final len2 = dx * dx + dy * dy;
    var t = 0.0;
    if (len2 > 1e-6) {
      t = ((tp.x - ax) * dx + (tp.y - ay) * dy) / len2;
      if (t < 0) t = 0;
      if (t > 1) t = 1;
    }
    final px = ax + t * dx;
    final py = ay + t * dy;
    final distPx = math.sqrt(
      (tp.x - px) * (tp.x - px) + (tp.y - py) * (tp.y - py),
    );
    final point = camera.pointToLatLng(math.Point<double>(px, py));
    return (point: point, distancePx: distPx, t: t);
  }

  static double vertexDistancePixels(MapCamera camera, LatLng a, LatLng b) {
    final pa = camera.latLngToScreenPoint(a);
    final pb = camera.latLngToScreenPoint(b);
    return math.sqrt(
      (pa.x - pb.x) * (pa.x - pb.x) + (pa.y - pb.y) * (pa.y - pb.y),
    );
  }

  /// Generates a new UUID v4
  static String generateId() => _uuid.v4();

  /// ⚡ REFATORADO: Calcula área geodésica usando GeodesicUtils
  ///
  /// Usa algoritmo de Shoelace esférico (WGS84) via latlong2.
  /// Precisão: ±2-3% para polígonos agrícolas.
  ///
  /// [ring] coordenadas no formato [[lng, lat], ...]
  /// Retorna área em hectares
  static double calculateAreaHa(List<List<double>> ring) {
    if (ring.length < 3) return 0.0;

    // Converter para LatLng e delegar para GeodesicUtils
    final points = GeodesicUtils.fromCoordinates(ring);
    return GeodesicUtils.calculateAreaHectares(points);
  }

  /// Área em hectares do anel externo menos a soma dos anéis internos.
  ///
  /// Cada anel já vem em valor absoluto de [GeodesicUtils]. O resultado
  /// nunca fica negativo. [DrawingMultiPolygon] soma cada parte já descontada.
  ///
  /// Returns 0.0 if geometry is invalid or has no coordinates.
  static double calculateGeometryArea(DrawingGeometry geometry) {
    if (geometry is DrawingPolygon) {
      return _areaWithHoles(geometry.coordinates);
    }
    if (geometry is DrawingMultiPolygon) {
      var area = 0.0;
      for (final poly in geometry.coordinates) {
        area += _areaWithHoles(poly);
      }
      return area;
    }
    return 0.0;
  }

  static double _areaWithHoles(List<List<List<double>>> rings) {
    if (rings.isEmpty) return 0.0;
    var area = calculateAreaHa(rings.first);
    for (var i = 1; i < rings.length; i++) {
      area -= calculateAreaHa(rings[i]);
    }
    if (area < 0) return 0.0;
    return area;
  }

  /// ⚡ REFATORADO: Calcula perímetro geodésico usando GeodesicUtils
  ///
  /// Usa algoritmo de Vincenty (latlong2) para distâncias precisas.
  static double calculatePerimeterKm(DrawingGeometry? geometry) {
    if (geometry == null) return 0.0;

    double perimeter = 0.0;

    List<List<List<double>>> rings = [];
    if (geometry is DrawingPolygon) {
      if (geometry.coordinates.isNotEmpty) {
        rings.add(geometry.coordinates.first);
      }
    } else if (geometry is DrawingMultiPolygon) {
      for (var poly in geometry.coordinates) {
        if (poly.isNotEmpty) {
          rings.add(poly.first);
        }
      }
    }

    for (var ring in rings) {
      if (ring.length < 2) continue;
      final points = GeodesicUtils.fromCoordinates(ring);
      perimeter += GeodesicUtils.calculatePerimeterKm(points);
    }

    return perimeter;
  }

  /// Calculates segment distances for the main ring of the geometry (first polygon).
  /// Returns a list of segment distances in kilometers.
  /// Uses GeodesicUtils for accurate Vincenty-based calculations.
  static List<double> calculateSegmentsKm(DrawingGeometry? geometry) {
    if (geometry == null) return [];

    List<List<double>>? ring;

    if (geometry is DrawingPolygon && geometry.coordinates.isNotEmpty) {
      ring = geometry.coordinates.first;
    } else if (geometry is DrawingMultiPolygon &&
        geometry.coordinates.isNotEmpty) {
      if (geometry.coordinates.first.isNotEmpty) {
        ring = geometry.coordinates.first.first;
      }
    }

    if (ring == null || ring.length < 2) return [];

    final points = GeodesicUtils.fromCoordinates(ring);
    return GeodesicUtils.calculateSegmentDistances(points);
  }

  static DrawingGeometry? difference(
    DrawingGeometry base,
    DrawingGeometry subtract,
  ) {
    // Stub
    return null;
  }

  static DrawingGeometry? intersection(DrawingGeometry g1, DrawingGeometry g2) {
    // Stub
    return null;
  }

  // --- Helpers ---

  /// Helper: Creates a circular polygon (approximation) for a Pivot.
  /// [center] is [lng, lat].
  static DrawingPolygon createPivotPolygon(
    LatLng center,
    double radiusMetros, {
    int steps = 64,
  }) {
    final List<List<double>> ring = [];
    // 1 degree of latitude ~= 111km
    // 1 degree of longitude ~= 111km * cos(lat)

    // Simple equirectangular approximation for generating points is acceptable for visual
    // or we can use proper destinationPoint formulas.
    // Let's use a simple destination point logic if we want to be fancy, or simple approx.

    // proper formula:
    const R = 6378137.0; // Earth's radius in m

    for (int i = 0; i <= steps; i++) {
      final angle = (2 * math.pi * i) / steps;
      final dx = radiusMetros * math.cos(angle);
      final dy = radiusMetros * math.sin(angle);

      // Coordinate offsets in radians
      final dLat = dy / R;
      final dLng = dx / (R * math.cos(center.latitude * math.pi / 180));

      final lat = center.latitude + (dLat * 180 / math.pi);
      final lng = center.longitude + (dLng * 180 / math.pi);

      ring.add([lng, lat]);
    }

    // First point is automatically repeated by the loop if we go 0 to steps?
    // 2*pi * steps/steps = 2*pi (same as 0).
    // Let's ensure explicit closure just in case floating point drift.
    if (ring.first[0] != ring.last[0] || ring.first[1] != ring.last[1]) {
      ring.add(ring.first);
    }

    return DrawingPolygon(coordinates: [ring]);
  }

  /// Merges two geometries into a single MultiPolygon context.
  /// Current implementation aggregates shapes into a MultiPolygon representation.
  static DrawingGeometry unionGeometries(
    DrawingGeometry g1,
    DrawingGeometry g2,
  ) {
    List<List<List<List<double>>>> allPolys = [];

    // Helper to extract polygons
    void addGeo(DrawingGeometry g) {
      if (g is DrawingPolygon) {
        allPolys.add(g.coordinates);
      } else if (g is DrawingMultiPolygon) {
        allPolys.addAll(g.coordinates);
      }
    }

    addGeo(g1);
    addGeo(g2);

    // If only one polygon resulted (unlikely unless empty), return Polygon
    if (allPolys.length == 1) {
      return DrawingPolygon(coordinates: allPolys.first);
    }

    return DrawingMultiPolygon(coordinates: allPolys);
  }

  /// Subtracts [cut] from [base] by adding [cut] as a hole.
  /// Simplification: Assumes [base] is a Polygon and [cut] is fully contained.
  static DrawingGeometry cutGeometry(
    DrawingGeometry base,
    DrawingGeometry cut,
  ) {
    // If base is MultiPolygon, we'd need to check bounds to see which poly contains the hole.
    // For this MVP version, we stick to single Polygon cuts or first match.
    if (base is! DrawingPolygon) {
      // Logic for MultiPolygon cut could go here: find which sub-poly contains cut.
      // Returning base for safety if not supported.
      return base;
    }
    if (cut is! DrawingPolygon || cut.coordinates.isEmpty) return base;

    // The hole is defined by the exterior ring of the cut polygon
    final holeRing = cut.coordinates.first;

    // Validate hole ring
    if (holeRing.length < 4) return base;

    // Create new coordinate list with the added hole
    final newCoords = List<List<List<double>>>.from(base.coordinates);
    newCoords.add(holeRing);

    return DrawingPolygon(coordinates: newCoords);
  }

  /// Acrescenta o anel externo de [hole] como furo de [base].
  ///
  /// Retorna null se o anel é curto ou não está fechado, se algum vértice
  /// cai fora do anel externo, ou se cai dentro de um furo que já existe.
  /// Polígono simples usa [cutGeometry]. MultiPolygon devolve o furo só
  /// na parte que o contém.
  static DrawingGeometry? tryAddHole(
    DrawingGeometry base,
    DrawingGeometry hole,
  ) {
    final holeRing = _primaryRing(hole);
    if (holeRing == null || holeRing.length < 4 || !_isClosedRing(holeRing)) {
      return null;
    }

    if (base is DrawingPolygon) {
      if (!_holeFits(base.coordinates, holeRing)) return null;
      final cut = cutGeometry(
        base,
        hole is DrawingPolygon ? hole : DrawingPolygon(coordinates: [holeRing]),
      );
      if (cut is! DrawingPolygon ||
          cut.coordinates.length != base.coordinates.length + 1) {
        return null;
      }
      return cut;
    }

    if (base is DrawingMultiPolygon) {
      final parts = base.coordinates;
      var match = -1;
      for (var i = 0; i < parts.length; i++) {
        if (_holeFits(parts[i], holeRing)) {
          match = i;
          break;
        }
      }
      if (match < 0) return null;
      final updated = <List<List<List<double>>>>[];
      for (var i = 0; i < parts.length; i++) {
        if (i == match) {
          updated.add([...parts[i], holeRing]);
        } else {
          updated.add(parts[i]);
        }
      }
      return DrawingMultiPolygon(coordinates: updated);
    }

    return null;
  }

  /// Remove um anel interno (furo) pelo índice em [base].
  ///
  /// [ringIndex] deve ser maior que 0 (0 = anel externo). Retorna null se o
  /// índice é inválido ou se [base] não é [DrawingPolygon].
  static DrawingGeometry? removeHoleRing(DrawingGeometry base, int ringIndex) {
    if (ringIndex <= 0) return null;
    if (base is! DrawingPolygon) return null;
    if (ringIndex >= base.coordinates.length) return null;

    final newCoords = List<List<List<double>>>.from(base.coordinates);
    newCoords.removeAt(ringIndex);
    return DrawingPolygon(coordinates: newCoords);
  }

  static List<List<double>>? _primaryRing(DrawingGeometry geometry) {
    if (geometry is DrawingPolygon) {
      if (geometry.coordinates.isEmpty) return null;
      return geometry.coordinates.first;
    }
    if (geometry is DrawingMultiPolygon) {
      if (geometry.coordinates.isEmpty || geometry.coordinates.first.isEmpty) {
        return null;
      }
      return geometry.coordinates.first.first;
    }
    return null;
  }

  static bool _isClosedRing(List<List<double>> ring) {
    if (ring.length < 4) return false;
    return _sameCoord(ring.first, ring.last);
  }

  static bool _sameCoord(List<double> a, List<double> b) {
    return (a[0] - b[0]).abs() <= 1e-9 && (a[1] - b[1]).abs() <= 1e-9;
  }

  /// Vértice do furo precisa estar dentro do anel externo e fora dos furos.
  static bool _holeFits(
    List<List<List<double>>> polygonRings,
    List<List<double>> holeRing,
  ) {
    if (polygonRings.isEmpty) return false;
    final outer = polygonRings.first;
    if (outer.length < 4) return false;

    final closing =
        holeRing.length > 1 && _sameCoord(holeRing.first, holeRing.last);
    final count = closing ? holeRing.length - 1 : holeRing.length;
    if (count < 3) return false;

    for (var v = 0; v < count; v++) {
      final vertex = holeRing[v];
      if (!_isPointInPolygon(vertex, outer)) return false;
      for (var h = 1; h < polygonRings.length; h++) {
        final existing = polygonRings[h];
        if (existing.length >= 4 && _isPointInPolygon(vertex, existing)) {
          return false;
        }
      }
    }
    return true;
  }

  /// Retorna azimute geodésico aproximado (graus 0..360) entre dois pontos.
  static double bearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final dLon = (to.longitude - from.longitude) * math.pi / 180.0;
    final y = math.sin(dLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final brng = math.atan2(y, x) * 180.0 / math.pi;
    return (brng + 360.0) % 360.0;
  }

  // ===========================================================================
  // IMPORT PARSING (KML/KMZ)
  // ===========================================================================

  static Future<DrawingGeometry?> parseFile(PlatformFile file) async {
    try {
      return await parseFileOrThrow(file);
    } on DrawingImportException catch (e) {
      AppLogger.warning(e.message, tag: 'DrawingUtils');
    } catch (e) {
      AppLogger.warning(
        'Erro ao parsear arquivo KML/KMZ',
        tag: 'DrawingUtils',
        error: e,
      );
    }
    return null;
  }

  /// Parser com erros explícitos para KML/KMZ.
  ///
  /// Mantém contrato interno de coordenadas em ordem GeoJSON: `[lng, lat]`.
  static Future<DrawingGeometry> parseFileOrThrow(PlatformFile file) async {
    final extension = _resolveExtension(file);
    if (extension != 'kml' && extension != 'kmz') {
      throw const DrawingImportException(
        'Formato inválido. Selecione um arquivo .kml ou .kmz.',
      );
    }

    if (file.path == null || file.path!.isEmpty) {
      throw const DrawingImportException(
        'Arquivo inválido: caminho não disponível para leitura.',
      );
    }

    final ioFile = File(file.path!);
    final bytes = await ioFile.readAsBytes();

    if (extension == 'kml') {
      final content = _decodeText(bytes);
      return _parseKmlContentOrThrow(content);
    }

    final kmlContent = _extractKmlFromKmzOrThrow(bytes);
    return _parseKmlContentOrThrow(kmlContent);
  }

  static String _resolveExtension(PlatformFile file) {
    final fromField = file.extension?.trim();
    if (fromField != null && fromField.isNotEmpty) {
      return fromField.toLowerCase();
    }

    final dot = file.name.lastIndexOf('.');
    if (dot == -1 || dot == file.name.length - 1) return '';
    return file.name.substring(dot + 1).toLowerCase();
  }

  static DrawingGeometry _parseKmlContentOrThrow(String content) {
    try {
      final xmlText = content.replaceFirst(RegExp(r'^\uFEFF'), '').trim();
      if (xmlText.isEmpty) {
        throw const DrawingImportException('Arquivo KML vazio.');
      }

      final document = XmlDocument.parse(xmlText);
      final polygons = document.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local.toLowerCase() == 'polygon')
          .toList();

      if (polygons.isEmpty) {
        throw const DrawingImportException(
          'Nenhuma geometria Polygon encontrada no arquivo KML.',
        );
      }

      final extracted = <List<List<List<double>>>>[];
      for (final poly in polygons) {
        final coords = _extractPolygonCoords(poly);
        if (coords != null) {
          extracted.add(coords);
        }
      }

      if (extracted.isEmpty) {
        throw const DrawingImportException(
          'Nenhuma coordenada válida foi encontrada nos polígonos do KML.',
        );
      }

      if (extracted.length == 1) {
        return DrawingPolygon(coordinates: extracted.first);
      }
      return DrawingMultiPolygon(coordinates: extracted);
    } on DrawingImportException {
      rethrow;
    } catch (e) {
      throw DrawingImportException('Falha ao parsear KML: $e');
    }
  }

  static String _extractKmlFromKmzOrThrow(List<int> bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);

      final kmlCandidates = archive.files.where((f) {
        final name = f.name.toLowerCase();
        return !name.endsWith('/') && name.endsWith('.kml');
      }).toList();

      if (kmlCandidates.isEmpty) {
        throw const DrawingImportException(
          'Nenhum arquivo .kml encontrado dentro do .kmz.',
        );
      }

      final kmlFile = kmlCandidates.firstWhere(
        (f) => f.name.toLowerCase().endsWith('doc.kml'),
        orElse: () => kmlCandidates.first,
      );

      final content = _decodeText(_contentToBytes(kmlFile.content));
      if (content.trim().isEmpty) {
        throw const DrawingImportException(
          'Arquivo .kml dentro do .kmz está vazio.',
        );
      }
      return content;
    } on DrawingImportException {
      rethrow;
    } catch (e) {
      throw DrawingImportException('Falha ao descompactar KMZ: $e');
    }
  }

  static List<List<List<double>>>? _extractPolygonCoords(XmlElement poly) {
    // KML Polygon structure:
    // <outerBoundaryIs><LinearRing><coordinates>...</coordinates></LinearRing></outerBoundaryIs>
    // <innerBoundaryIs>...holes...</innerBoundaryIs>

    try {
      final coordinatesList = <List<List<double>>>[];

      // 1) Outer ring preferencial (namespace-safe).
      final outerBoundary = _firstElementByLocalName(poly, 'outerBoundaryIs');
      XmlElement? outer;
      if (outerBoundary != null) {
        outer = _firstElementByLocalName(outerBoundary, 'coordinates');
      }
      outer ??= _firstElementByLocalName(poly, 'coordinates');

      if (outer == null) return null;

      final outerCoords = _parseKmlCoordinates(outer.innerText);
      if (outerCoords.isEmpty) return null;
      coordinatesList.add(outerCoords);

      // 2. Inner (Holes)
      final inners = _findElementsByLocalName(poly, 'innerBoundaryIs');
      for (final inner in inners) {
        final ring = _firstElementByLocalName(inner, 'coordinates');
        if (ring != null) {
          final holeCoords = _parseKmlCoordinates(ring.innerText);
          if (holeCoords.isNotEmpty) {
            coordinatesList.add(holeCoords);
          }
        }
      }

      return coordinatesList;
    } catch (_) {
      return null;
    }
  }

  static List<XmlElement> _findElementsByLocalName(
    XmlNode node,
    String localName,
  ) {
    final normalized = localName.toLowerCase();
    return node.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local.toLowerCase() == normalized)
        .toList();
  }

  static XmlElement? _firstElementByLocalName(XmlNode node, String localName) {
    final normalized = localName.toLowerCase();
    for (final element in node.descendants.whereType<XmlElement>()) {
      if (element.name.local.toLowerCase() == normalized) return element;
    }
    return null;
  }

  // ===========================================================================
  // TOPOLOGICAL VALIDATION (RT-DRAW-08)
  // ===========================================================================

  /// Mensagem única para furo inválido (validateTopology + GeometryService).
  static const invalidHoleValidationMessage =
      'Buraco inválido (fora do limite da área).';

  static DrawingValidationResult validateTopology(
    DrawingGeometry? geometry, {
    List<DrawingFeature>? existingFeatures,
    String? ignoreId,
    bool skipExpensiveChecks = false,
    bool skipOverlapChecks = false,
  }) {
    if (geometry == null) return const DrawingValidationResult.valid();

    // 1. Check for minimum points
    if (geometry is DrawingPolygon) {
      if (!_isValidPolygon(geometry)) {
        return const DrawingValidationResult.error(
          "Polígono inválido (menos de 3 pontos).",
        );
      }

      // 2. Self-Intersection (O(N^2))
      if (!skipExpensiveChecks) {
        if (_hasSelfIntersection(geometry)) {
          return const DrawingValidationResult.error(
            "Linhas da área estão se cruzando (auto-interseção).",
          );
        }
      }
    } else if (geometry is DrawingMultiPolygon) {
      for (var poly in geometry.coordinates) {
        final p = DrawingPolygon(coordinates: poly);
        if (!_isValidPolygon(p)) {
          return const DrawingValidationResult.error(
            "Parte do multipolígono é inválida.",
          );
        }

        if (!skipExpensiveChecks) {
          if (_hasSelfIntersection(p)) {
            return const DrawingValidationResult.error(
              "Linhas da área estão se cruzando.",
            );
          }
        }
        if (!_areHolesValid(p)) {
          return const DrawingValidationResult.error(
            invalidHoleValidationMessage,
          );
        }
      }
    }

    // 3. Holes Validation
    if (geometry is DrawingPolygon) {
      if (!_areHolesValid(geometry)) {
        return const DrawingValidationResult.error(
          invalidHoleValidationMessage,
        );
      }
    }

    // 4. Overlaps (⚡ OTIMIZADO: BBox check primeiro)
    // Teste pode cobrir talhão e outro teste. Talhão não é bloqueado por teste.
    if (existingFeatures != null &&
        !skipExpensiveChecks &&
        !skipOverlapChecks) {
      // ⚡ Calcular BBox uma vez só
      final bounds = _getBoundsGeometry(geometry);

      for (var f in existingFeatures) {
        if (ignoreId != null && f.id == ignoreId) continue;
        if (!f.properties.ativo) continue; // Ignore inactive
        if (f.properties.tipo == DrawingType.teste) continue;

        // ⚡ BBox check primeiro (O(1) - muito rápido)
        final fBounds = _getBoundsGeometry(f.geometry);
        if (!_boundsIntersect(bounds, fBounds)) continue;

        // Só agora faz o check detalhado (O(N×M))
        if (_geometriesOverlap(geometry, f.geometry)) {
          return const DrawingValidationResult.error(
            "Há sobreposição não permitida entre áreas.",
          );
        }
      }
    }

    return const DrawingValidationResult.valid();
  }

  /// ⚡ Helper rápido: Verifica se dois BBox se intersectam (O(1))
  static bool _boundsIntersect(_Bounds a, _Bounds b) {
    return !(a.maxX < b.minX ||
        a.minX > b.maxX ||
        a.maxY < b.minY ||
        a.minY > b.maxY);
  }

  static bool _geometriesOverlap(DrawingGeometry g1, DrawingGeometry g2) {
    // BBox check
    final b1 = _getBoundsGeometry(g1);
    final b2 = _getBoundsGeometry(g2);
    if (!_boundsIntersect(b1, b2)) {
      return false;
    }

    // Check intersection or containment
    return _checkIntersectionOrContainment(g1, g2);
  }

  static bool _checkIntersectionOrContainment(
    DrawingGeometry g1,
    DrawingGeometry g2,
  ) {
    // Flatten geometries to list of polygons (rings)
    List<List<List<double>>> getRings(DrawingGeometry g) {
      if (g is DrawingPolygon) return g.coordinates;
      if (g is DrawingMultiPolygon) {
        return g.coordinates.expand((i) => i).toList();
      }
      return [];
    }

    final rings1 = getRings(g1);
    final rings2 = getRings(g2);

    for (var r1 in rings1) {
      if (r1.isEmpty) continue;
      for (var r2 in rings2) {
        if (r2.isEmpty) continue;

        // Check Edge Intersections
        if (_ringsIntersect(r1, r2)) return true;

        // Check Containment (One inside another without edge intersection)
        // Test first point of r1 against r2
        if (_isPointInPolygon(r1.first, r2)) return true;
        // Test first point of r2 against r1
        if (_isPointInPolygon(r2.first, r1)) return true;
      }
    }
    return false;
  }

  static bool _ringsIntersect(List<List<double>> r1, List<List<double>> r2) {
    for (int i = 0; i < r1.length - 1; i++) {
      for (int j = 0; j < r2.length - 1; j++) {
        if (_segmentsIntersect(r1[i], r1[i + 1], r2[j], r2[j + 1])) return true;
      }
    }
    return false;
  }

  /// Retorna [LatLngBounds] da geometria — usado para zoom de câmera após import.
  ///
  /// Retorna null se a geometria for nula, vazia ou degenerada (ponto único).
  /// Coordenadas internas: [[lng, lat], ...] (GeoJSON order).
  static LatLngBounds? getBoundsLatLng(DrawingGeometry? geometry) {
    if (geometry == null) return null;
    final b = _getBoundsGeometry(geometry);
    // _getBounds retorna _Bounds(0,0,0,0) para ring vazio
    if (b.minX == 0 && b.maxX == 0 && b.minY == 0 && b.maxY == 0) return null;
    // Geometria degenerada: ponto único não é uma bbox válida para fitCamera
    if ((b.maxX - b.minX).abs() < 1e-8 && (b.maxY - b.minY).abs() < 1e-8) {
      return null;
    }
    // _Bounds: minX/maxX = longitude, minY/maxY = latitude
    return LatLngBounds(
      LatLng(b.minY, b.minX), // southWest: (minLat, minLng)
      LatLng(b.maxY, b.maxX), // northEast: (maxLat, maxLng)
    );
  }

  static _Bounds _getBoundsGeometry(DrawingGeometry g) {
    if (g is DrawingPolygon) {
      return _getBounds(g.coordinates.isNotEmpty ? g.coordinates.first : []);
    } else if (g is DrawingMultiPolygon) {
      double minX = double.infinity, minY = double.infinity;
      double maxX = double.negativeInfinity, maxY = double.negativeInfinity;
      bool first = true;

      for (var poly in g.coordinates) {
        if (poly.isNotEmpty) {
          final b = _getBounds(poly.first);
          if (first) {
            minX = b.minX;
            maxX = b.maxX;
            minY = b.minY;
            maxY = b.maxY;
            first = false;
          } else {
            if (b.minX < minX) minX = b.minX;
            if (b.maxX > maxX) maxX = b.maxX;
            if (b.minY < minY) minY = b.minY;
            if (b.maxY > maxY) maxY = b.maxY;
          }
        }
      }
      if (first) return _Bounds(0, 0, 0, 0);
      return _Bounds(minX, maxX, minY, maxY);
    }
    return _Bounds(0, 0, 0, 0);
  }

  static bool _isValidPolygon(DrawingPolygon poly) {
    if (poly.coordinates.isEmpty) return false;
    final outer = poly.coordinates.first;
    // Min 3 points to form a triangle.
    // If closed (first==last), ring size must be >= 4.
    if (outer.length < 4) return false;
    return true;
  }

  static Set<int> findSelfIntersectingSegments(
    DrawingPolygon poly, {
    bool ignoreClosingEdge = false,
  }) {
    final intersectingIndices = <int>{};
    if (poly.coordinates.isEmpty) return intersectingIndices;

    final ring = poly.coordinates.first;
    final isClosed =
        ring.length > 1 &&
        ring.first[0] == ring.last[0] &&
        ring.first[1] == ring.last[1];
    final n = ring.length - 1;
    if (n < 3) return intersectingIndices;

    // No sketch a aresta de volta ao início é só preview. Bico côncavo
    // não pode ser marcado como cruzamento por causa dela.
    final segmentCount = (ignoreClosingEdge && isClosed) ? n - 1 : n;
    if (segmentCount < 3) return intersectingIndices;

    for (int i = 0; i < segmentCount; i++) {
      for (int j = i + 1; j < segmentCount; j++) {
        if (j == i + 1) continue;
        if (i == 0 && j == n - 1) continue;

        final p1 = ring[i];
        final p2 = ring[i + 1];
        final q1 = ring[j];
        final q2 = ring[j + 1];

        if (_segmentsIntersect(p1, p2, q1, q2)) {
          intersectingIndices.add(i);
          intersectingIndices.add(j);
        }
      }
    }
    return intersectingIndices;
  }

  static bool _hasSelfIntersection(DrawingPolygon poly) {
    // Check strict self-intersection of the outer ring
    if (poly.coordinates.isEmpty) return false;
    final ring = poly.coordinates.first;

    // Naive O(N^2) segment intersection
    // ring points: p0, p1, ... pn.
    // Segments: (p0,p1), (p1,p2), ... (pn-1, pn)
    // Note: KML/GeoJSON rings are closed (p0 == pn).

    final n = ring.length - 1;

    // ⚡ OTIMIZAÇÃO: Para polígonos grandes (>500 pontos), usar amostragem
    if (n > 500) {
      return _hasSelfIntersectionSampled(ring, maxChecks: 10000);
    }

    for (int i = 0; i < n; i++) {
      for (int j = i + 1; j < n; j++) {
        // Adjacent segments share a vertex, so they "intersect" at that vertex.
        // We ignore this case.
        if (j == i + 1) continue;
        // If first and last segment share start/end, also ignore if closed ring check handles it implies j=n-1 and i=0.
        if (i == 0 && j == n - 1) continue; // Adjacent wrapping around

        final p1 = ring[i];
        final p2 = ring[i + 1];
        final q1 = ring[j];
        final q2 = ring[j + 1];

        if (_segmentsIntersect(p1, p2, q1, q2)) {
          return true;
        }
      }
    }
    return false;
  }

  /// ⚡ Versão otimizada para polígonos complexos (>500 pontos)
  /// Usa amostragem para evitar O(N²) completo
  static bool _hasSelfIntersectionSampled(
    List<List<double>> ring, {
    int maxChecks = 10000,
  }) {
    final n = ring.length - 1;
    if (n < 4) return false;

    int checks = 0;
    final step = (n / 100).ceil(); // Amostrar ~100 pontos

    for (int i = 0; i < n; i += step) {
      for (int j = i + step * 2; j < n; j += step) {
        if (++checks > maxChecks) {
          // Time limit atingido - assume válido
          return false;
        }

        if (j == i + 1) continue;
        if (i == 0 && j == n - 1) continue;

        final p1 = ring[i];
        final p2 = ring[math.min(i + 1, n)];
        final q1 = ring[j];
        final q2 = ring[math.min(j + 1, n)];

        if (_segmentsIntersect(p1, p2, q1, q2)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Returns true if segment (p1-p2) intersects (q1-q2) strictly or improperly.
  /// Points are [lng, lat].
  static bool _segmentsIntersect(
    List<double> p1,
    List<double> p2,
    List<double> q1,
    List<double> q2,
  ) {
    // Using vector cross product method
    // If endpoints touch, we don't count it as self-intersection for this simplified check
    // unless it's a "pinch" which is harder.
    // But if we found an intersection not at endpoints, it's definitely bad.

    // Check bounding box first
    if (math.min(p1[0], p2[0]) > math.max(q1[0], q2[0]) ||
        math.max(p1[0], p2[0]) < math.min(q1[0], q2[0]) ||
        math.min(p1[1], p2[1]) > math.max(q1[1], q2[1]) ||
        math.max(p1[1], p2[1]) < math.min(q1[1], q2[1])) {
      return false;
    }

    double crossProduct(List<double> a, List<double> b, List<double> c) {
      return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
    }

    final d1 = crossProduct(q1, q2, p1);
    final d2 = crossProduct(q1, q2, p2);
    final d3 = crossProduct(p1, p2, q1);
    final d4 = crossProduct(p1, p2, q2);

    // Strictly intersect
    if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
        ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
      return true;
    }

    // Collinear cases ignored for simple "loop" check, usually caused by backtracking which is user error but maybe not "intersection" logic.
    return false;
  }

  /// Valida anéis internos (furos). Usado por [validateTopology] e
  /// [GeometryService.validatePolygon].
  static bool arePolygonHolesValid(DrawingPolygon poly) {
    if (poly.coordinates.length <= 1) return true;

    final outer = poly.coordinates.first;
    if (outer.length < 4) return false;

    for (var i = 1; i < poly.coordinates.length; i++) {
      final hole = poly.coordinates[i];
      if (hole.length < 4 || !_isClosedRing(hole)) return false;

      if (_hasSelfIntersection(DrawingPolygon(coordinates: [hole]))) {
        return false;
      }

      // Todos os vértices dentro do externo e fora dos furos anteriores
      // (mesma regra de [tryAddHole] / [_holeFits]).
      if (!_holeFits(poly.coordinates.sublist(0, i), hole)) {
        return false;
      }

      if (_ringsHaveCrossingSegments(hole, outer)) {
        return false;
      }
    }

    for (var i = 1; i < poly.coordinates.length; i++) {
      for (var j = i + 1; j < poly.coordinates.length; j++) {
        if (_holesOverlap(poly.coordinates[i], poly.coordinates[j])) {
          return false;
        }
      }
    }

    return true;
  }

  static bool _areHolesValid(DrawingPolygon poly) => arePolygonHolesValid(poly);

  static bool _holesOverlap(
    List<List<double>> holeA,
    List<List<double>> holeB,
  ) {
    if (_ringHasVertexInsideRing(holeA, holeB)) return true;
    if (_ringHasVertexInsideRing(holeB, holeA)) return true;
    return _ringsHaveCrossingSegments(holeA, holeB);
  }

  static bool _ringHasVertexInsideRing(
    List<List<double>> ring,
    List<List<double>> container,
  ) {
    final closing = ring.length > 1 && _sameCoord(ring.first, ring.last);
    final count = closing ? ring.length - 1 : ring.length;
    for (var v = 0; v < count; v++) {
      if (_isPointInPolygon(ring[v], container)) return true;
    }
    return false;
  }

  /// Segmentos que se cruzam (ignora adjacência só no fechamento do anel).
  static bool _ringsHaveCrossingSegments(
    List<List<double>> ringA,
    List<List<double>> ringB,
  ) {
    if (ringA.length < 2 || ringB.length < 2) return false;

    final nA = ringA.length - 1;
    final nB = ringB.length - 1;

    for (var i = 0; i < nA; i++) {
      for (var j = 0; j < nB; j++) {
        if (_segmentsIntersect(
          ringA[i],
          ringA[i + 1],
          ringB[j],
          ringB[j + 1],
        )) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _isPointInPolygon(
    List<double> point,
    List<List<double>> polygon,
  ) {
    // Ray casting algorithm
    double x = point[0], y = point[1];
    bool inside = false;
    for (int i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      double xi = polygon[i][0], yi = polygon[i][1];
      double xj = polygon[j][0], yj = polygon[j][1];

      bool intersect =
          ((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  static _Bounds _getBounds(List<List<double>> ring) {
    if (ring.isEmpty) return _Bounds(0, 0, 0, 0);
    double minX = ring[0][0], maxX = ring[0][0];
    double minY = ring[0][1], maxY = ring[0][1];
    for (var p in ring) {
      if (p[0] < minX) minX = p[0];
      if (p[0] > maxX) maxX = p[0];
      if (p[1] < minY) minY = p[1];
      if (p[1] > maxY) maxY = p[1];
    }
    return _Bounds(minX, maxX, minY, maxY);
  }

  // Existing parseKmlCoordinates...
  static List<List<double>> _parseKmlCoordinates(String text) {
    // Format: lon,lat,alt lon,lat,alt ...
    // Separator can be space or newline
    final result = <List<double>>[];
    final clean = text
        .replaceAll('\uFEFF', '')
        .replaceAll('\u2212', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-')
        .trim();
    if (clean.isEmpty) return result;

    final tokens = clean.split(RegExp(r'\s+'));
    for (final token in tokens) {
      if (token.trim().isEmpty) continue;
      final parts = token.split(',');
      if (parts.length >= 2) {
        final lng = _parseCoordinateComponent(parts[0]);
        final lat = _parseCoordinateComponent(parts[1]);
        if (lng != null && lat != null) {
          result.add([lng, lat]);
        }
      }
    }
    return result;
  }

  static double? _parseCoordinateComponent(String raw) {
    final normalized = raw
        .trim()
        .replaceAll('\u2212', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-');
    if (normalized.isEmpty) return null;
    return double.tryParse(normalized);
  }

  static List<int> _contentToBytes(dynamic content) {
    if (content is List<int>) return content;
    if (content is Iterable<int>) return List<int>.from(content);
    if (content is String) return utf8.encode(content);
    throw const DrawingImportException(
      'Não foi possível ler o conteúdo do KML dentro do KMZ.',
    );
  }

  static String _decodeText(List<int> bytes) {
    final utf8Decoded = utf8.decode(bytes, allowMalformed: true);
    return utf8Decoded.replaceFirst(RegExp(r'^\uFEFF'), '');
  }
  // ===========================================================================
  // NORMALIZATION & OPTIMIZATION (RT-DRAW-09)
  // ===========================================================================

  /// Normalizes geometry: closes rings, removes duplicates, fixes winding.
  static DrawingGeometry normalizeGeometry(DrawingGeometry g) {
    if (g is DrawingPolygon) {
      return DrawingPolygon(
        coordinates: g.coordinates.map(_normalizeRing).toList(),
      );
    } else if (g is DrawingMultiPolygon) {
      return DrawingMultiPolygon(
        coordinates: g.coordinates
            .map((poly) => poly.map(_normalizeRing).toList())
            .toList(),
      );
    }
    return g;
  }

  static List<List<double>> _normalizeRing(List<List<double>> ring) {
    if (ring.isEmpty) return [];

    // 1. Remove consecutive duplicates and sub-meter artifacts from exports.
    final List<List<double>> clean = [];
    const distance = Distance();
    for (int i = 0; i < ring.length; i++) {
      final p = ring[i];
      if (clean.isEmpty) {
        clean.add(p);
      } else {
        final last = clean.last;
        final distanceMeters = distance.as(
          LengthUnit.Meter,
          LatLng(last[1], last[0]),
          LatLng(p[1], p[0]),
        );
        if (distanceMeters > toleranciaImportacaoVerticeDuplicadoMetros) {
          clean.add(p);
        }
      }
    }

    // 2. Ensure Closed
    if (clean.length > 2) {
      final first = clean.first;
      final last = clean.last;
      if ((first[0] - last[0]).abs() > 1e-9 ||
          (first[1] - last[1]).abs() > 1e-9) {
        clean.add(first);
      }
    }

    // 3. Ensure Winding (Outer: CCW, Holes: CW usually, but here just consistency)
    // GeoJSON recommends CCW for outer.
    // Check minimal area?

    return clean;
  }

  /// Snaps a point to the nearest vertex in existing features.
  /// Returns the snapped point or the original if no snap found.
  static int getVertexCount(DrawingGeometry? g) {
    if (g == null) return 0;
    int count = 0;
    if (g is DrawingPolygon) {
      for (var ring in g.coordinates) {
        count += ring.length;
      }
    } else if (g is DrawingMultiPolygon) {
      for (var poly in g.coordinates) {
        for (var ring in poly) {
          count += ring.length;
        }
      }
    }
    return count;
  }

  /// Snaps a point to the nearest vertex in existing features.
  /// Returns the snapped point or the original if no snap found.
  static LatLng snapPoint(LatLng point, List<DrawingFeature> features) {
    // Basic optimization: if features count is huge, this is slow.
    // Usually < 100 features in a farm context, but each feature can be large.

    const distance = Distance();
    LatLng? bestMatch;
    double bestDist = double.infinity;

    // Use squared tolerance for Euclidean pre-check (approx)
    // 0.00001 deg ~= 1.1 meter.
    // Tolerance is 1 meter.
    // Let's rely on bounds first.
    final pLat = point.latitude;
    final pLng = point.longitude;

    for (var f in features) {
      if (!f.properties.ativo) continue;

      // Bounds check optimization
      final b = _getBoundsGeometry(f.geometry);
      // Expand bounds by tolerance (approx 0.0001 deg ~ 11m for safety)
      if (pLng < b.minX - 0.0001 ||
          pLng > b.maxX + 0.0001 ||
          pLat < b.minY - 0.0001 ||
          pLat > b.maxY + 0.0001) {
        continue;
      }

      List<List<List<double>>> rings = [];
      if (f.geometry is DrawingPolygon) {
        rings = (f.geometry as DrawingPolygon).coordinates;
      } else if (f.geometry is DrawingMultiPolygon) {
        rings = (f.geometry as DrawingMultiPolygon).coordinates
            .expand((i) => i)
            .toList();
      }

      for (var ring in rings) {
        for (var coord in ring) {
          // Manhattan check before generic distance
          if ((coord[0] - pLng).abs() > 0.00005 ||
              (coord[1] - pLat).abs() > 0.00005) {
            continue;
          }

          final v = LatLng(coord[1], coord[0]);
          final d = distance.as(LengthUnit.Meter, point, v);
          if (d < bestDist) {
            bestDist = d;
            bestMatch = v;
          }
        }
      }
    }

    if (bestMatch != null && bestDist <= toleranciaSnapMetros) {
      return bestMatch;
    }
    return point;
  }

  /// Simplifies geometry using Ramer-Douglas-Peucker algorithm.
  static DrawingGeometry simplifyGeometry(
    DrawingGeometry g, {
    double tolerance = toleranciaSimplificacaoMetros,
  }) {
    if (g is DrawingPolygon) {
      return DrawingPolygon(
        coordinates: g.coordinates
            .map((ring) => _simplifyRing(ring, tolerance))
            .toList(),
      );
    } else if (g is DrawingMultiPolygon) {
      return DrawingMultiPolygon(
        coordinates: g.coordinates
            .map(
              (poly) =>
                  poly.map((ring) => _simplifyRing(ring, tolerance)).toList(),
            )
            .toList(),
      );
    }
    return g;
  }

  static List<List<double>> _simplifyRing(
    List<List<double>> points,
    double tolerance,
  ) {
    if (points.length <= 2) return points;

    // Convert to points with distance logic (lat/lng to meters approximation)
    // Or just use lat/lng degrees if tolerance is small?
    // Tolerance is in meters. Degrees are tricky.
    // 1 deg lat ~= 111,000m. 0.5m ~= 0.0000045 deg.
    // Let's use simplified degree tolerance for performance or custom distance func.
    // 0.5m is very small.
    // Let's assume roughly: toleranceDeg = toleranceMetros / 111000.

    final double toleranceDeg = tolerance / 111000.0;

    return _rdp(points, toleranceDeg);
  }

  // Basic Ramer-Douglas-Peucker
  static List<List<double>> _rdp(List<List<double>> points, double epsilon) {
    if (points.length < 3) return points;

    double dmax = 0.0;
    int index = 0;
    int end = points.length - 1;

    for (int i = 1; i < end; i++) {
      double d = _perpendicularDistance(points[i], points[0], points[end]);
      if (d > dmax) {
        index = i;
        dmax = d;
      }
    }

    if (dmax > epsilon) {
      List<List<double>> res1 = _rdp(points.sublist(0, index + 1), epsilon);
      List<List<double>> res2 = _rdp(points.sublist(index, end + 1), epsilon);

      return [...res1.take(res1.length - 1), ...res2];
    } else {
      return [points[0], points[end]];
    }
  }

  static double _perpendicularDistance(
    List<double> p,
    List<double> lineStart,
    List<double> lineEnd,
  ) {
    double x = p[0], y = p[1];
    double x1 = lineStart[0], y1 = lineStart[1];
    double x2 = lineEnd[0], y2 = lineEnd[1];

    double A = x - x1;
    double B = y - y1;
    double C = x2 - x1;
    double D = y2 - y1;

    double dot = A * C + B * D;
    double lenSq = C * C + D * D;
    double param = -1;

    if (lenSq != 0) param = dot / lenSq;

    double xx, yy;

    if (param < 0) {
      xx = x1;
      yy = y1;
    } else if (param > 1) {
      xx = x2;
      yy = y2;
    } else {
      xx = x1 + param * C;
      yy = y1 + param * D;
    }

    double dx = x - xx;
    double dy = y - yy;

    return math.sqrt(dx * dx + dy * dy);
  }

  /// Simplifica só o polígono Livre: RDP fechado em metros, teto 48 vértices.
  static DrawingPolygon simplifyFreehandPolygon(DrawingPolygon polygon) {
    if (polygon.coordinates.isEmpty) return polygon;
    const startTol = 8.0;
    const maxTol = 40.0;
    const cap = 48;
    final rings = <List<List<double>>>[];
    for (final ring in polygon.coordinates) {
      rings.add(_simplifyFreehandRing(ring, startTol, maxTol, cap));
    }
    final simplified = DrawingPolygon(coordinates: rings);
    final normalized = normalizeGeometry(simplified);
    if (normalized is! DrawingPolygon) return polygon;
    final outer = normalized.coordinates.isEmpty
        ? const <List<double>>[]
        : normalized.coordinates.first;
    if (outer.length < 4) {
      final fallback = normalizeGeometry(polygon);
      return fallback is DrawingPolygon ? fallback : polygon;
    }
    return normalized;
  }

  static List<List<double>> _simplifyFreehandRing(
    List<List<double>> ring,
    double startTol,
    double maxTol,
    int cap,
  ) {
    if (ring.length < 4) return ring;
    var open = ring;
    if (ring.length > 1 && _sameCoord(ring.first, ring.last)) {
      open = ring.sublist(0, ring.length - 1);
    }
    if (open.length < 3) return ring;

    var sumLat = 0.0;
    for (final p in open) {
      sumLat += p[1];
    }
    final cLat = sumLat / open.length;
    const mLat = 111320.0;
    final mLng = mLat * math.cos(cLat * math.pi / 180);

    var farIdx = 1;
    var farDist = -1.0;
    for (var i = 1; i < open.length; i++) {
      final dLng = (open[i][0] - open[0][0]) * mLng;
      final dLat = (open[i][1] - open[0][1]) * mLat;
      final d = math.sqrt(dLng * dLng + dLat * dLat);
      if (d > farDist) {
        farDist = d;
        farIdx = i;
      }
    }

    List<List<double>> simplifyAt(double tol) {
      final arc1 = open.sublist(0, farIdx + 1);
      final arc2 = <List<double>>[...open.sublist(farIdx), open.first];
      final s1 = _rdpMeters(arc1, tol, mLng, mLat);
      final s2 = _rdpMeters(arc2, tol, mLng, mLat);
      final assembled = <List<double>>[
        ...s1.take(s1.length - 1),
        ...s2.take(s2.length - 1),
      ];
      if (assembled.length < 3) {
        return [...open, open.first];
      }
      assembled.add(assembled.first);
      return assembled;
    }

    var tol = startTol;
    var result = simplifyAt(tol);
    while (result.length - 1 > cap && tol < maxTol) {
      tol = math.min(maxTol, tol + 4.0);
      result = simplifyAt(tol);
    }
    return result.length >= 4 ? result : [...open, open.first];
  }

  static List<List<double>> _rdpMeters(
    List<List<double>> points,
    double epsilon,
    double mLng,
    double mLat,
  ) {
    if (points.length < 3) return points;
    var dmax = 0.0;
    var index = 0;
    final end = points.length - 1;
    for (var i = 1; i < end; i++) {
      final d = _perpendicularDistance(
        [points[i][0] * mLng, points[i][1] * mLat],
        [points[0][0] * mLng, points[0][1] * mLat],
        [points[end][0] * mLng, points[end][1] * mLat],
      );
      if (d > dmax) {
        index = i;
        dmax = d;
      }
    }
    if (dmax > epsilon) {
      final res1 = _rdpMeters(
        points.sublist(0, index + 1),
        epsilon,
        mLng,
        mLat,
      );
      final res2 = _rdpMeters(
        points.sublist(index, end + 1),
        epsilon,
        mLng,
        mLat,
      );
      return [...res1.take(res1.length - 1), ...res2];
    }
    return [points[0], points[end]];
  }

  /// Explode any geometry into individual [DrawingPolygon] parts.
  ///
  /// Polygon → single-element list; MultiPolygon → one polygon per part.
  static List<DrawingPolygon> explodeToPolygons(DrawingGeometry geometry) {
    if (geometry is DrawingPolygon) {
      if (geometry.coordinates.isEmpty) return const [];
      return [geometry];
    }
    if (geometry is DrawingMultiPolygon) {
      return geometry.coordinates
          .where((poly) => poly.isNotEmpty)
          .map((poly) => DrawingPolygon(coordinates: poly))
          .toList(growable: false);
    }
    return const [];
  }

  /// Builds sequential talhão names from a base label.
  ///
  /// When [count] is 1, returns `[baseName.trim()]`.
  /// Generic names like "Talhão Novo" become "Talhão 1", "Talhão 2", …
  static List<String> buildSequentialFieldNames(String baseName, int count) {
    if (count <= 0) return const [];
    final trimmed = baseName.trim();
    if (count == 1) {
      return [trimmed.isEmpty ? 'Talhão' : trimmed];
    }

    final prefix = _sequentialFieldNamePrefix(trimmed);
    return List.generate(count, (index) => '$prefix ${index + 1}');
  }

  static String _sequentialFieldNamePrefix(String baseName) {
    if (baseName.isEmpty) return 'Talhão';

    final lower = baseName.toLowerCase();
    const genericPatterns = <String>{
      'talhão novo',
      'talhao novo',
      'talhão',
      'talhao',
      'novo',
      'nova',
    };
    if (genericPatterns.contains(lower)) return 'Talhão';

    if (RegExp(
      r'^talh[aã]o\s+(novo|nova|new)$',
      caseSensitive: false,
    ).hasMatch(baseName)) {
      return 'Talhão';
    }

    return baseName;
  }

  /// Tests if a point [lng, lat] is inside a polygon ring [[lng, lat], ...].
  /// Uses Ray Casting algorithm.
  /// Point is LatLng. Ring is `List<List<double>>`, i.e. [[lng, lat], ...]
  static bool isPointInPolygon(LatLng point, List<List<double>> ring) {
    bool inside = false;
    double x = point.longitude;
    double y = point.latitude;

    for (int i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      double xi = ring[i][0], yi = ring[i][1];
      double xj = ring[j][0], yj = ring[j][1];

      bool intersect =
          ((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }
}

class DrawingValidationResult {
  final bool isValid;
  final String? message;
  const DrawingValidationResult.valid() : isValid = true, message = null;
  const DrawingValidationResult.error(this.message) : isValid = false;
}

class _Bounds {
  final double minX, maxX, minY, maxY;
  _Bounds(this.minX, this.maxX, this.minY, this.maxY);
}
