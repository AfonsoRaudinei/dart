import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/ui/sheets/sheet_client_search_field.dart';
import 'package:soloforte_app/core/contracts/i_active_visit_context_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/presentation/screens/novo_case_sheet.dart';

import 'fake_teste_execucao_lookup.dart';

void main() {
  testWidgets('pré-preenche contexto da visita e mantém campo editável', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.avaliacao,
              initialVisitContext: const ActiveVisitContext(
                sessionId: 'visit-1',
                clientId: 'client-1',
                clientName: 'José Augusto Miranda',
                farmId: 'farm-1',
                farmName: 'Fazenda Boa Vista',
                fieldId: 'field-1',
                fieldName: 'Talhão Norte',
                fieldAreaHa: 42.5,
                city: 'Porto Nacional',
                state: 'TO',
              ),
              onClose: () {},
              onPublicar: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = tester.widgetList<TextFormField>(find.byType(TextFormField));
    final values = fields.map((field) => field.controller!.text).toList();

    expect(values, contains('José Augusto Miranda'));
    expect(values, contains('Fazenda Boa Vista'));
    expect(values, contains('Porto Nacional - TO'));
    expect(values, contains('Talhão Norte'));
    expect(values, contains('42.5'));
    expect(find.text('Cliente Visita'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Nome ajustado');
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'Nome ajustado',
    );
  });

  testWidgets(
    'após pré-preenchimento da visita, trocar cliente não duplica produtor',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clientLookupProvider.overrideWithValue(_FakeClientLookup()),
            fakeTesteExecucaoLookupOverride,
          ],
          child: MaterialApp(
            home: Scaffold(
              body: NovoCaseSheet(
                lat: -10.0,
                lng: -48.0,
                tipo: CaseTipo.avaliacao,
                initialVisitContext: const ActiveVisitContext(
                  sessionId: 'visit-1',
                  clientId: 'client-1',
                  clientName: 'José Augusto Miranda',
                  farmId: 'farm-1',
                  farmName: 'Fazenda Boa Vista',
                  fieldId: 'field-1',
                  fieldName: 'Talhão Norte',
                  fieldAreaHa: 42.5,
                  city: 'Porto Nacional',
                  state: 'TO',
                ),
                onClose: () {},
                onPublicar: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Produtor'),
            )
            .controller!
            .text,
        'José Augusto Miranda',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Fazenda'),
            )
            .controller!
            .text,
        'Fazenda Boa Vista',
      );

      await tester.enterText(
        find.byKey(const Key('sheet_client_search')),
        'Cliente',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cliente Selecionável').last);
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Produtor'),
            )
            .controller!
            .text,
        'José Augusto Miranda',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Fazenda'),
            )
            .controller!
            .text,
        'Fazenda Boa Vista',
      );
    },
  );

  testWidgets('Antes/Depois mantém valor digitado em Teste produto', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.antesDepois,
              onClose: () {},
              onPublicar: (_) {},
            ),
          ),
        ),
      ),
    );

    final addParametroButton = find.widgetWithText(
      OutlinedButton,
      'Adicionar Parâmetro',
    );
    await tester.ensureVisible(addParametroButton);
    await tester.tap(addParametroButton);
    await tester.pump();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(5), 'Número de Grãos');
    await tester.enterText(fields.at(6), '10');
    await tester.enterText(fields.at(7), '12');
    await tester.pump();

    expect(tester.widget<TextFormField>(fields.at(7)).controller!.text, '12');
  });

  testWidgets('Resultado não exibe seletor branco duplicado de produtor', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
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

    expect(find.text('Buscar Produtor/Fazenda'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'Produtor *'), findsOneWidget);
    expect(find.text('Buscar cliente (opcional)'), findsOneWidget);
    expect(find.byType(DropdownButton<String>), findsNothing);
  });

  testWidgets('selecionar cliente não preenche produtor e propaga clientId', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.avaliacao,
              onClose: () {},
              onPublicar: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Buscar cliente (opcional)'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('sheet_client_search')),
      'Cliente',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cliente Selecionável').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextFormField>(find.widgetWithText(TextFormField, 'Produtor'))
          .controller!
          .text,
      '',
    );

    final busca = tester.widget<SheetClientSearchField>(
      find.byType(SheetClientSearchField),
    );
    expect(busca.selectedClientId, 'client-2');
  });

  testWidgets('Antes/Depois: selecionar cliente não duplica Produtor/Fazenda', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.antesDepois,
              onClose: () {},
              onPublicar: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('sheet_client_search')),
      'Cliente',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cliente Selecionável').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextFormField>(find.widgetWithText(TextFormField, 'Produtor'))
          .controller!
          .text,
      '',
    );
  });

  testWidgets(
    'edição manual em Produtor/Fazenda não é sobrescrita ao trocar cliente',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clientLookupProvider.overrideWithValue(_FakeClientLookup()),
            fakeTesteExecucaoLookupOverride,
          ],
          child: MaterialApp(
            home: Scaffold(
              body: NovoCaseSheet(
                lat: -10.0,
                lng: -48.0,
                tipo: CaseTipo.avaliacao,
                onClose: () {},
                onPublicar: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final produtorField = find.widgetWithText(TextFormField, 'Produtor *');
      final produtorController = tester
          .widget<TextFormField>(produtorField)
          .controller!;
      await tester.enterText(produtorField, 'Nome manual do produtor');
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('sheet_client_search')),
        'Cliente',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cliente Selecionável').last);
      await tester.pumpAndSettle();

      expect(produtorController.text, 'Nome manual do produtor');
    },
  );
}

class _FakeClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async {
    return (await listAtivos()).where((c) => c.id == id).firstOrNull;
  }

  @override
  Future<List<ClientSummary>> listAtivos() async => const [
    ClientSummary(id: 'client-1', name: 'Cliente Visita', active: true),
    ClientSummary(id: 'client-2', name: 'Cliente Selecionável', active: true),
  ];
}
