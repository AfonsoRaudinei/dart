import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/presentation/screens/novo_case_sheet.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_produtor_field.dart';

void main() {
  testWidgets('permite produtor preenchido sem selecionar cliente', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.resultado,
              onClose: () {},
              onPublicar: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Produtor *'),
      'Produtor livre',
    );

    expect(
      tester
          .widget<TextFormField>(
            find.widgetWithText(TextFormField, 'Produtor *'),
          )
          .controller!
          .text,
      'Produtor livre',
    );
    await tester.pump();
    expect(
      find.text('Não está nos seus clientes. O nome vale só para este case.'),
      findsOneWidget,
    );
  });

  testWidgets('busca e nome livre são o mesmo campo', (
    tester,
  ) async {
    ClientSummary? selected;
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: MarketingProdutorField(
              controller: controller,
              clientId: null,
              onClientChanged: (client) => selected = client,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byKey(const Key('marketing_produtor_busca')), 'alf');
    await tester.pumpAndSettle();
    expect(find.text('Fazenda Beta'), findsNothing);
    await tester.tap(find.text('Fazenda Alfa').last);
    await tester.pumpAndSettle();

    expect(selected?.id, 'client-alfa');
    expect(selected?.name, 'Fazenda Alfa');
    expect(controller.text, 'Fazenda Alfa');
  });

  test('MarketingCase sem clientId permanece válido', () {
    final now = DateTime.utc(2026, 9, 8);
    final marketingCase = MarketingCase(
      id: 'case-no-client',
      tipo: CaseTipo.avaliacao,
      visibilidade: PlanoMarketing.prata,
      lat: -10,
      lng: -48,
      localizacaoTexto: 'Cidade - UF',
      produtorFazenda: 'Produtor manual',
      produtoUtilizado: 'Produto',
      criadoEm: now,
      atualizadoEm: now,
    );

    expect(marketingCase.clientId, isNull);
    expect(marketingCase.produtorFazenda, 'Produtor manual');
  });
}

class _FakeClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async {
    return (await listAtivos()).where((c) => c.id == id).firstOrNull;
  }

  @override
  Future<List<ClientSummary>> listAtivos() async => const [
    ClientSummary(id: 'client-alfa', name: 'Fazenda Alfa', active: true),
    ClientSummary(id: 'client-beta', name: 'Fazenda Beta', active: true),
  ];
}
