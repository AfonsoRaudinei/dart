import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/state/hidden_occurrences_state.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_access_reader_provider.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/occurrence_detail_report_actions.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_detail_sheet.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_repository.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_report.dart';
import 'package:soloforte_app/ui/components/map/occurrence_pins.dart';
import 'package:soloforte_app/ui/components/map/widgets/isolated_marker_layers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('pt_BR'));

  final remoteRow = <String, dynamic>{
    'id': 'occ-vinculo',
    'client_id': 'cliente-consultor',
    'category': 'agua',
    'type': 'Alta',
    'description': 'Poça na entrada do talhão',
    'created_at': '2026-11-30T10:19:05Z',
    'latitude': -10.11,
    'longitude': -48.74,
  };

  Occurrence linkedPin({String viewerId = 'produtor'}) {
    return linkedOccurrenceForMap(
      ProducerLinkRepository.occurrenceRowsFromRemote([remoteRow]).single,
      clientId: 'cliente-consultor',
      viewerId: viewerId,
    );
  }

  test('occurrenceSourceId tira o sufixo de cache', () {
    expect(occurrenceSourceId('occ-1_cache_user-a'), 'occ-1');
  });

  test('occurrencePinAlreadyShownKeys colapsa cópia cache para o id remoto', () {
    expect(
      occurrencePinAlreadyShownKeys({'occ_occ-1_cache_user-a'}),
      contains('occ_occ-1'),
    );
  });

  test('overlay do vínculo não entra se o pin próprio já está', () {
    final alreadyShown = occurrencePinAlreadyShownKeys({
      'occ_occ-1_cache_user-a',
    });
    expect(
      alreadyShown.contains('occ_${occurrenceSourceId('occ-1')}'),
      isTrue,
    );
  });

  test('pin do vínculo mantém categoria, urgência e descrição', () {
    final pin = linkedPin();

    expect(pin.category, 'agua');
    expect(pin.type, 'Alta');
    expect(pin.description, 'Poça na entrada do talhão');
    expect(pin.cachedByUserId, 'produtor');
    expect(OccurrenceDetailSheet.occurrencePinCorrectionEligible(pin), isFalse);
  });

  test('sem identidade local o pin continua somente leitura', () {
    expect(linkedPin(viewerId: '').cachedByUserId, isNotNull);
  });

  test('linhas do relatório do vínculo usam categoria e urgência', () {
    final rows = linkedOccurrenceReportRows(
      ProducerLinkRepository.occurrenceRowsFromRemote([remoteRow]),
    );

    expect(rows.single['category'], 'agua');
    expect(rows.single['type'], 'Alta');
  });

  test('relatório do vínculo leva os campos e a descrição inteira', () {
    final texto = 'Lagarta na bordadura. ' * 8;
    final lidas = ProducerLinkRepository.occurrenceRowsFromRemote([
      {
        ...remoteRow,
        'description': texto,
        'estadio_fenologico': 'V4',
        'recomendacao_acao': 'Monitorar',
        'metricas_json': {
          'insetos': {'nivel': 2},
        },
        'amostra_solo': true,
      },
    ]);
    final linha = linkedOccurrenceReportRows(lidas).single;

    expect(linha['description'], texto.trim());
    expect(linha['estadio_fenologico'], 'V4');
    expect(linha['recomendacao_acao'], 'Monitorar');
    expect(linha['metricas_json'], '{"insetos":{"nivel":2}}');
    expect(linha['amostra_solo'], 1);

    final pino = linkedOccurrenceForMap(
      lidas.single,
      clientId: 'cliente-consultor',
      viewerId: 'produtor',
    );
    expect(pino.estadioFenologico, 'V4');
    expect(pino.recomendacaoAcao, 'Monitorar');
    expect(pino.metricasJson, '{"insetos":{"nivel":2}}');
    expect(pino.amostraSolo, isTrue);
  });

  test('a consulta do vínculo pede o dono e os arquivos', () {
    final colunas = ProducerLinkRepository.linkedOccurrenceColumns;
    for (final coluna in [
      'user_id',
      'photo_path',
      'fotos_categorias_json',
      'audio_path',
    ]) {
      expect(colunas, contains(coluna));
    }

    final pino = linkedOccurrenceForMap(
      ProducerLinkRepository.occurrenceRowsFromRemote([
        {
          ...remoteRow,
          'user_id': 'dono',
          'photo_path': 'media/a.jpg',
          'audio_path': 'media/audio_a.m4a',
        },
      ]).single,
      clientId: 'cliente-consultor',
      viewerId: 'produtor',
    );

    // Sem o dono, a chave do arquivo no Storage não existe.
    expect(pino.ownerUserId, 'dono');
    expect(pino.photoPath, 'media/a.jpg');
    expect(pino.audioPath, 'media/audio_a.m4a');
    expect(pino.cachedByUserId, 'produtor');
  });

  testWidgets('nome abaixo do pino cabe no marcador', (tester) async {
    final marcador = OccurrencePinGenerator.buildMarkers(
      markerData: [
        OccurrenceMarkerData(
          id: 'occ-area',
          occurrence: linkedPin(),
          position: const LatLng(-10, -48),
          category: 'area_visitada',
          urgency: 'Info',
          status: '',
          pinLegend: 'Produtor com nome comprido',
        ),
      ],
      onPinTap: (_) {},
    ).single;

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(
            child: SizedBox(
              width: marcador.width,
              height: marcador.height,
              child: marcador.child,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('detalhe do vínculo mostra Água, o cliente e não deixa alterar', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesService(
      await SharedPreferences.getInstance(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(preferences),
          linkedClientNamesProvider.overrideWith(
            (ref) async => {'cliente-consultor': 'Cliente do Vínculo'},
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => OccurrenceDetailSheet.show(
                context,
                linkedPin(),
                allowPinCorrection: true,
              ),
              child: const Text('abrir-detalhe'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir-detalhe'));
    await tester.pumpAndSettle();

    expect(find.text('Água'), findsOneWidget);
    expect(find.text('Doença'), findsNothing);
    expect(find.text('Urgência Alta'), findsOneWidget);
    expect(find.text('Cliente do Vínculo'), findsOneWidget);
    expect(find.text('Cliente não encontrado'), findsNothing);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Excluir ocorrência'), findsNothing);
    expect(find.text('Abrir relatório'), findsNothing);
    expect(find.text('Exportar HTML'), findsNothing);
    expect(find.text('Corrigir posição'), findsNothing);
  });

  testWidgets('relatório de ocorrência de outra conta só leva ao mapa', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: Text('host'))),
    );
    final actions = occurrenceReportHtmlViewerActions(
      ProviderScope.containerOf(tester.element(find.text('host'))),
      linkedPin(),
    );

    expect(actions.onEdit, isNull);
    expect(actions.onConfirm, isNull);
    expect(actions.onDelete, isNull);
    expect(actions.onPublish, isNull);
    expect(actions.onViewLocation, isNotNull);
  });
}
