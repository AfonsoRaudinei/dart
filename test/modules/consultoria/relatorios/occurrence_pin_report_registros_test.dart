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

class _PinRepository extends OccurrenceRepository {
  _PinRepository(this.rows);

  final List<Occurrence> rows;

  @override
  Future<List<Occurrence>> getPlantioOccurrencesByFieldId(
    String fieldId,
  ) async => [
    for (final row in rows)
      if (row.category == 'plantio' && row.fieldId == fieldId) row,
  ];

  @override
  Future<List<Occurrence>> getOccurrencesByGroupId(String groupId) async => [
    for (final row in rows)
      if (row.id == groupId || row.groupId == groupId) row,
  ];
}

const _lat = -10.407533;
const _lng = -49.115974;

// Plantio do talhão: é dele que o registro de Nódulos herda os dados.
final _plantio = Occurrence(
  id: 'plantio-1',
  type: 'Baixa',
  description: '',
  category: 'plantio',
  status: 'confirmed',
  fieldId: 'talhao-10',
  cultura: 'Soja',
  safra: '2026/2027',
  cultivar: 'Domínio',
  dataPlantio: '2026-11-28',
  dataEmergencia: '2026-12-02',
  cicloDias: 115,
  lat: -10.5,
  long: -49.2,
  createdAt: DateTime.utc(2026, 11, 28, 12),
  syncStatus: 'synced',
);

final _nodulos = Occurrence(
  id: 'g1',
  groupId: 'g1',
  type: 'Baixa',
  description: 'Nódulos bons para o estádio',
  category: 'nodulos',
  categoriasJson: '["nodulos"]',
  notasCategoriasJson: '{"nodulos":"Nodulação começando bem."}',
  status: 'draft',
  estadioFenologico: 'V2',
  lat: _lat,
  long: _lng,
  createdAt: DateTime.utc(2026, 12, 16, 15),
  syncStatus: 'pending_sync',
);

final _ervas = Occurrence(
  id: 'o2',
  groupId: 'g1',
  type: 'Média',
  description: '',
  category: 'ervas_daninhas',
  categoriasJson: '["daninhas"]',
  metricasJson: '{"daninhas":{"severidade":2}}',
  status: 'draft',
  fieldId: 'talhao-10',
  cultura: 'Soja',
  safra: '2026/2027',
  cultivar: 'Domínio',
  dataPlantio: '2026-11-28',
  dataEmergencia: '2026-12-02',
  cicloDias: 115,
  estadioFenologico: 'V4',
  lat: _lat,
  long: _lng,
  createdAt: DateTime.utc(2026, 12, 25, 12),
  syncStatus: 'pending_sync',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('pt_BR'));

  Future<String> render(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var html = '';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          occurrenceRepositoryProvider.overrideWithValue(
            _PinRepository([_plantio, _nodulos, _ervas]),
          ),
          settingsRepositoryProvider.overrideWithValue(
            SettingsRepository(preferences),
          ),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () async {
                html = await buildOccurrenceReportHtml(ref, _nodulos);
              },
              child: const Text('gerar'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('gerar'));
    await tester.pumpAndSettle();
    return html;
  }

  testWidgets(
    'cada registro traz a própria urgência e o topo não escolhe uma',
    (tester) async {
      final html = await render(tester);

      expect(html, contains('Nódulos · Ervas Daninhas'));
      expect(html, contains('16/12/2026 a 25/12/2026'));
      expect('Urgência baixa'.allMatches(html), hasLength(1));
      expect('Urgência média'.allMatches(html), hasLength(1));
      expect(html, contains('Registro 1 · 16/12/2026'));
      expect(html, contains('Registro 2 · 25/12/2026'));
      expect(html, isNot(contains('Criado em')));
      expect(html, isNot(contains('Histórico')));
    },
  );

  testWidgets('dias após o plantio contam até a data de cada registro', (
    tester,
  ) async {
    final html = await render(tester);

    // Nódulos (16/12) herda o plantio do talhão; Ervas Daninhas é de 25/12.
    expect(
      html,
      contains('18 dias após o plantio · 14 dias após a emergência'),
    );
    expect(
      html,
      contains('27 dias após o plantio · 23 dias após a emergência'),
    );
  });

  testWidgets('plantio e local do pin aparecem uma vez só, no topo', (
    tester,
  ) async {
    final html = await render(tester);

    expect(html, contains('Dados do plantio'));
    expect(html, contains('Soja · 2026/2027'));
    expect(html, contains('115 dias'));
    expect('>Cultivar<'.allMatches(html), hasLength(1));
    expect('>Plantio<'.allMatches(html), hasLength(1));
    expect('>Localização<'.allMatches(html), hasLength(1));
  });

  testWidgets('dentro do registro a categoria não se repete', (tester) async {
    final html = await render(tester);

    expect(html, contains('Nodulação começando bem.'));
    expect(html, isNot(contains('<p class="sf-note-label">')));
    expect(
      html,
      isNot(contains('<p class="sf-group-label">Ervas Daninhas</p>')),
    );
    expect('sf-chapter sf-registro'.allMatches(html), hasLength(2));
  });
}
