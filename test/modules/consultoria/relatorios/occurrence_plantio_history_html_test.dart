import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_repository.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/infra/occurrence_report_html_builder.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';

class _PlantioRepository extends OccurrenceRepository {
  _PlantioRepository(this.rows);

  final List<Occurrence> rows;

  @override
  Future<List<Occurrence>> getPlantioOccurrencesByFieldId(
    String fieldId,
  ) async {
    final normalized = fieldId.trim();
    return [
      for (final row in rows)
        if (row.fieldId?.trim() == normalized) row,
    ];
  }

  @override
  Future<List<Occurrence>> getOccurrencesByGroupId(String groupId) async {
    return [
      for (final row in rows)
        if (row.id == groupId || row.groupId == groupId) row,
    ];
  }
}

Occurrence _plantio({
  required String id,
  required String dataPlantio,
  required double lat,
  required double lng,
  required DateTime createdAt,
}) {
  return Occurrence(
    id: id,
    type: 'Média',
    description: 'Plantio $id',
    category: 'plantio',
    status: 'confirmed',
    fieldId: 'talhao-3',
    safra: '2026/2027',
    dataPlantio: dataPlantio,
    lat: lat,
    long: lng,
    createdAt: createdAt,
    syncStatus: 'synced',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('relatório de plantio junta datas e localizações do talhão', (
    tester,
  ) async {
    final first = _plantio(
      id: 'p1',
      dataPlantio: '2026-11-01',
      lat: -10.21,
      lng: -48.31,
      createdAt: DateTime.utc(2026, 11, 2),
    );
    final second = _plantio(
      id: 'p2',
      dataPlantio: '2026-11-04',
      lat: -10.28,
      lng: -48.36,
      createdAt: DateTime.utc(2026, 11, 5),
    );
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var html = '';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          occurrenceRepositoryProvider.overrideWithValue(
            _PlantioRepository([first, second]),
          ),
          settingsRepositoryProvider.overrideWithValue(
            SettingsRepository(preferences),
          ),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              return TextButton(
                onPressed: () async {
                  html = await buildOccurrenceReportHtml(ref, second);
                },
                child: const Text('gerar'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('gerar'));
    await tester.pumpAndSettle();

    expect(html, contains('Registro 1 · 01/11/2026'));
    expect('sf-chapter sf-registro'.allMatches(html), hasLength(2));
    expect(html, contains('01/11/2026'));
    expect(html, contains('04/11/2026'));
    expect(html, contains('query=-10.210000,-48.310000'));
    expect(html, contains('query=-10.280000,-48.360000'));
    expect(html, contains('Plantio p1'));
    expect(html, contains('Plantio p2'));
  });
}
