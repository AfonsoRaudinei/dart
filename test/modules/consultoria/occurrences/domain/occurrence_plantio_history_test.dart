import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence_pin_report.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence_plantio_history.dart';
import 'package:soloforte_app/ui/components/map/occurrence_pins.dart';

Occurrence _plantio({
  required String id,
  required DateTime createdAt,
  String? fieldId = 'talhao-3',
  String? safra = '2026/2027',
  String? dataPlantio,
  double lat = -10.2,
  double lng = -48.3,
  String category = 'plantio',
}) {
  return Occurrence(
    id: id,
    type: 'Média',
    description: 'Plantio',
    category: category,
    status: 'confirmed',
    createdAt: createdAt,
    fieldId: fieldId,
    safra: safra,
    dataPlantio: dataPlantio,
    lat: lat,
    long: lng,
    syncStatus: 'synced',
  );
}

void main() {
  test('dois plantios do mesmo talhão e safra viram um histórico', () {
    final first = _plantio(
      id: 'p1',
      createdAt: DateTime.utc(2026, 11, 2),
      dataPlantio: '2026-11-01',
      lat: -10.21,
    );
    final second = _plantio(
      id: 'p2',
      createdAt: DateTime.utc(2026, 11, 5),
      dataPlantio: '2026-11-04',
      safra: '2026/27',
      lat: -10.25,
    );
    final sequence = plantioHistorySequence([second, first], second);
    expect(sequence.map((o) => o.id), ['p1', 'p2']);
    expect(plantioReportStepDate(first), DateTime(2026, 11, 1));
    expect(
      collapseOccurrencePinCards([first, second], oldestFirst: true).single.id,
      'p2',
    );
    expect(
      occurrencePinReportCounts([first, second])[plantioHistoryKey(first)!],
      2,
    );
    expect(occurrenceReportCountLabel(second, 2), '2 plantios neste talhão');
    expect(
      occurrencePinReportChapterKey(second),
      occurrencePinReportChapterKey(first),
    );
    expect(
      occurrencePinReportLegacyChapterKeys(second, [first, second]),
      containsAll(['ocorrencia:p1', 'ocorrencia:p2']),
    );
  });

  test('safra diferente e plantio sem talhão ficam separados', () {
    final current = _plantio(id: 'atual', createdAt: DateTime.utc(2026, 11, 2));
    final otherSafra = _plantio(
      id: 'outra-safra',
      createdAt: DateTime.utc(2025, 11, 2),
      safra: '2025/2026',
    );
    final loose = _plantio(
      id: 'sem-talhao',
      createdAt: DateTime.utc(2026, 11, 3),
      fieldId: null,
    );
    expect(plantioHistoryKey(current), isNot(plantioHistoryKey(otherSafra)));
    expect(plantioHistoryKey(loose), isNull);
    expect(
      collapseOccurrencePinCards([
        current,
        otherSafra,
        loose,
      ], oldestFirst: true).map((o) => o.id),
      ['outra-safra', 'atual', 'sem-talhao'],
    );
  });

  test('mapa mostra um pin de plantio e mantém a doença no ponto', () {
    final first = _plantio(
      id: 'p1',
      createdAt: DateTime.utc(2026, 11, 2),
      lat: -10.21,
      lng: -48.31,
    );
    final second = _plantio(
      id: 'p2',
      createdAt: DateTime.utc(2026, 11, 6),
      lat: -10.28,
      lng: -48.36,
    );
    final disease = _plantio(
      id: 'd1',
      createdAt: DateTime.utc(2026, 11, 7),
      category: 'doenca',
      lat: -10.22,
      lng: -48.32,
    );
    final result = OccurrencePinGenerator.projectOccurrences([
      first,
      second,
      disease,
    ]);
    expect(result.markers.map((m) => m.id), ['p2', 'd1']);
    expect(result.markers.first.position.latitude, -10.28);
  });

  test('plantio sem field_id cai no talhão do ponto', () {
    const geometry =
        '{"type":"Polygon","coordinates":[[[-48.4,-10.3],[-48.2,-10.3],[-48.2,-10.1],[-48.4,-10.1],[-48.4,-10.3]]]}';
    final first = _plantio(
      id: 'p1',
      createdAt: DateTime.utc(2026, 11, 2),
      fieldId: null,
      lat: -10.21,
      lng: -48.31,
    ).copyWith(clientId: 'cli-1');
    final second = _plantio(
      id: 'p2',
      createdAt: DateTime.utc(2026, 11, 6),
      fieldId: null,
      lat: -10.28,
      lng: -48.36,
    ).copyWith(clientId: 'cli-1');
    final enriched = enrichPlantioFieldIds(
      [first, second],
      const [
        FieldSummary(
          id: 'talhao-3',
          name: 'Th 3',
          farmId: 'faz-1',
          clientId: 'cli-1',
          geometry: geometry,
        ),
      ],
    );
    expect(enriched.map((o) => o.fieldId), ['talhao-3', 'talhao-3']);
    final result = OccurrencePinGenerator.projectOccurrences(enriched);
    expect(result.markers.map((m) => m.id), ['p2']);
  });

  test('ocultar o plantio mais recente deixa o pin anterior', () {
    final first = _plantio(
      id: 'p1',
      createdAt: DateTime.utc(2026, 11, 2),
      lat: -10.21,
      lng: -48.31,
    );
    final second = _plantio(
      id: 'p2',
      createdAt: DateTime.utc(2026, 11, 6),
      lat: -10.28,
      lng: -48.36,
    );
    final visible = [
      for (final occurrence in [first, second])
        if (occurrence.id != 'p2') occurrence,
    ];
    final result = OccurrencePinGenerator.projectOccurrences(visible);
    expect(result.markers.map((m) => m.id), ['p1']);
  });

  test('sequência de outro pin continua pelo group_id', () {
    final first = Occurrence(
      id: 'raiz',
      groupId: 'raiz',
      type: 'Média',
      description: 'Ferrugem',
      category: 'doenca',
      status: 'confirmed',
      createdAt: DateTime.utc(2026, 12, 1),
    );
    final second = Occurrence(
      id: 'cont',
      groupId: 'raiz',
      type: 'Média',
      description: 'Avançou',
      category: 'doenca',
      status: 'confirmed',
      createdAt: DateTime.utc(2026, 12, 10),
    );
    expect(occurrencePinReportSequence([second, first]).map((o) => o.id), [
      'raiz',
      'cont',
    ]);
    expect(occurrencePinReportChapterKey(second), 'ocorrencia:raiz');
  });
}
