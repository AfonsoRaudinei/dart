import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_access_reader_provider.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/occurrence_detail_report_actions.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_detail_sheet.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_repository.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_report.dart';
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
    expect(find.text('Excluir'), findsNothing);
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
