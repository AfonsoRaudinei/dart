import 'dart:math' as math;

import 'occurrence.dart';
import 'occurrence_pin_report.dart';

/// Distância (m) até a qual duas ocorrências contam como "no mesmo ponto".
const double kOccurrenceSamePointToleranceMeters = 6;

/// Pins de grupos diferentes feitos no mesmo ponto: o de cima esconde os
/// outros no mapa. Devolve o registro mais recente de cada grupo vivo no
/// ponto de [pin] (inclusive o dele), do mais novo ao mais antigo.
///
/// Continuações do mesmo grupo já aparecem no histórico do pin e não entram
/// aqui como itens separados.
List<Occurrence> occurrencesAtSamePoint(
  Occurrence pin,
  Iterable<Occurrence> all, {
  double toleranceMeters = kOccurrenceSamePointToleranceMeters,
}) {
  final origin = pin.getCoordinates();
  if (origin == null) return [pin];

  final latestByGroup = <String, Occurrence>{};
  void consider(Occurrence occurrence) {
    if (!occurrencePinReportIsLive(occurrence)) return;
    final coords = occurrence.getCoordinates();
    if (coords == null) return;
    final meters = _metersBetween(
      origin['lat']!,
      origin['long']!,
      coords['lat']!,
      coords['long']!,
    );
    if (meters > toleranceMeters) return;
    final key = resolveOccurrenceGroupId(occurrence);
    final current = latestByGroup[key];
    if (current == null || occurrence.createdAt.isAfter(current.createdAt)) {
      latestByGroup[key] = occurrence;
    }
  }

  dedupeOccurrenceCopies(all).forEach(consider);
  // O pin tocado sempre entra, mesmo se o filtro acima o dispensar.
  latestByGroup.putIfAbsent(resolveOccurrenceGroupId(pin), () => pin);

  return latestByGroup.values.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
}

double _metersBetween(double lat1, double lon1, double lat2, double lon2) {
  const earth = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final meanLat = (lat1 + lat2) / 2 * math.pi / 180;
  final x = dLon * math.cos(meanLat);
  return earth * math.sqrt(dLat * dLat + x * x);
}
