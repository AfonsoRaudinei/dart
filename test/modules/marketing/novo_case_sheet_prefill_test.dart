import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/comparacao_acoes.dart';
import 'package:soloforte_app/core/contracts/i_active_visit_context_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/campo_teste_case_seed.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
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

    expect(find.text('José Augusto Miranda'), findsOneWidget);
    expect(values, contains('Fazenda Boa Vista'));
    expect(values, contains('Porto Nacional - TO'));
    expect(values, contains('Talhão Norte'));
    expect(values, contains('42.5'));
    expect(find.text('Cliente: Cliente Visita'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Nome ajustado');
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'Nome ajustado',
    );
  });

  testWidgets('trocar o produtor da visita limpa a fazenda do anterior', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        tipo: CaseTipo.avaliacao,
        visita: const ActiveVisitContext(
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
      ),
    );
    await tester.pumpAndSettle();
    expect(_texto(tester, 'Fazenda'), 'Fazenda Boa Vista');

    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    expect(_texto(tester, 'Fazenda'), isEmpty);

    await _escolherCliente(tester);
    expect(find.byKey(const Key('marketing_produtor_cartao')), findsOneWidget);
    expect(find.text('Cliente Selecionável'), findsOneWidget);
    // A localização veio da visita, não do cliente: fica como estava.
    expect(_texto(tester, 'Localização *'), 'Porto Nacional - TO');
  });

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

    final addParametroButton = find.byType(NovoParametroBotao);
    await tester.ensureVisible(addParametroButton);
    await tester.tap(addParametroButton);
    await tester.pump();

    final fields = find.byType(TextFormField);
    // Identificação (4), produtividade (1) e nomes das fotos (2) vêm antes.
    await tester.enterText(fields.at(7), 'Número de Grãos');
    await tester.enterText(fields.at(8), '10');
    await tester.enterText(fields.at(9), '12');
    await tester.pump();

    expect(tester.widget<TextFormField>(fields.at(9)).controller!.text, '12');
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
    expect(find.text('Buscar cliente (opcional)'), findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
  });

  testWidgets('escolher cliente preenche cidade e sugere as fazendas dele', (
    tester,
  ) async {
    MarketingCase? publicado;
    await tester.pumpWidget(
      _app(
        tipo: CaseTipo.antesDepois,
        campoTeste: const CampoTesteCaseSeed(
          drawingId: 'draw-1',
          nome: 'Teste A',
          areaHa: 2.5,
          photoPath: 'https://cdn.test/1.jpg',
        ),
        onPublicar: (c) => publicado = c,
      ),
    );
    // A foto da rede mantém o indicador girando: pumpAndSettle não serve.
    await tester.pump(const Duration(milliseconds: 300));

    await _escolherCliente(tester, assentar: false);
    expect(_texto(tester, 'Localização *'), 'Palmas');

    await tester.tap(find.text('Fazenda Santa Rita'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_texto(tester, 'Fazenda'), 'Fazenda Santa Rita');

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Produto utilizado *'),
      'Produto X',
    );
    await tester.ensureVisible(find.text('Deixar no meu mapa'));
    await tester.tap(find.text('Deixar no meu mapa'));
    await tester.pump();

    expect(publicado!.clientId, 'client-2');
    expect(publicado!.produtorFazenda, 'Cliente Selecionável');
    expect(publicado!.fazendaNome, 'Fazenda Santa Rita');
    expect(publicado!.localizacaoTexto, 'Palmas');
  });

  testWidgets('com teclado aberto, a lista de clientes fica visível', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(tipo: CaseTipo.avaliacao));
    await tester.pumpAndSettle();

    final busca = find.byKey(const Key('marketing_produtor_busca'));
    await tester.tap(busca);
    await tester.pumpAndSettle();

    expect(tester.getBottomLeft(busca).dy + 250, lessThanOrEqualTo(552));
  });

  testWidgets('trocar cliente leva junto a cidade que veio dele', (
    tester,
  ) async {
    await tester.pumpWidget(_app(tipo: CaseTipo.avaliacao));
    await tester.pumpAndSettle();
    await _escolherCliente(tester);

    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    expect(_texto(tester, 'Localização *'), isEmpty);
    expect(find.text('Fazenda Santa Rita'), findsNothing);
  });

  testWidgets('localização digitada não é trocada pela cidade do cliente', (
    tester,
  ) async {
    await tester.pumpWidget(_app(tipo: CaseTipo.avaliacao));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Localização *'),
      'Gurupi - TO',
    );
    await _escolherCliente(tester);
    expect(_texto(tester, 'Localização *'), 'Gurupi - TO');

    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    expect(_texto(tester, 'Localização *'), 'Gurupi - TO');
  });
}

Widget _app({
  required CaseTipo tipo,
  ActiveVisitContext? visita,
  CampoTesteCaseSeed? campoTeste,
  void Function(MarketingCase)? onPublicar,
}) {
  return ProviderScope(
    overrides: [
      clientLookupProvider.overrideWithValue(_FakeClientLookup()),
      iFarmLookupProvider.overrideWithValue(_FakeFarmLookup()),
      fakeTesteExecucaoLookupOverride,
    ],
    child: MaterialApp(
      home: Scaffold(
        body: NovoCaseSheet(
          lat: -10.0,
          lng: -48.0,
          tipo: tipo,
          initialVisitContext: visita,
          campoTeste: campoTeste,
          onClose: () {},
          onPublicar: onPublicar ?? (_) {},
        ),
      ),
    ),
  );
}

String _texto(WidgetTester tester, String label) => tester
    .widget<TextFormField>(find.widgetWithText(TextFormField, label))
    .controller!
    .text;

Future<void> _escolherCliente(
  WidgetTester tester, {
  bool assentar = true,
}) async {
  Future<void> esperar() async {
    if (assentar) {
      await tester.pumpAndSettle();
      return;
    }
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  await tester.enterText(
    find.byKey(const Key('marketing_produtor_busca')),
    'Selec',
  );
  await esperar();
  await tester.tap(find.text('Cliente Selecionável').last);
  await esperar();
}

class _FakeFarmLookup implements IFarmLookup {
  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async => [
    if (clientId == 'client-2')
      const FarmSummary(
        id: 'farm-2',
        clientId: 'client-2',
        name: 'Fazenda Santa Rita',
      ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async {
    return (await listAtivos()).where((c) => c.id == id).firstOrNull;
  }

  @override
  Future<List<ClientSummary>> listAtivos() async => const [
    ClientSummary(id: 'client-1', name: 'Cliente Visita', active: true),
    ClientSummary(
      id: 'client-2',
      name: 'Cliente Selecionável',
      active: true,
      city: 'Palmas',
    ),
  ];
}
