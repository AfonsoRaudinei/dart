import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/widgets/sheet_action_button.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/client.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/enums/cultura_tipo.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/client_list_filter_logic.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/client_list_filter_options.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/clients_providers.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/widgets/client_list_filters_sheet.dart';

Client _client(String id, {String city = '', double? area}) => Client(
  id: id,
  name: 'Cliente $id',
  phone: '',
  city: city,
  state: city.isEmpty ? '' : 'TO',
  areaTotal: area,
  active: true,
  createdAt: DateTime(2026),
);

const _soja = ClientListCulturaRow(tipo: CulturaTipo.soja, areaHa: 40);

Future<ProviderContainer> _abrir(
  WidgetTester tester, {
  required List<Client> clients,
  Map<String, List<ClientListCulturaRow>> culturas = const {},
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clientsListProvider.overrideWith((ref) async => clients),
        clientListCulturaIndexProvider.overrideWith((ref) async => culturas),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              ref.watch(clientsListProvider);
              ref.watch(clientListCulturaIndexProvider);
              return TextButton(
                onPressed: () => showClientListFiltersSheet(context),
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.text('abrir')));
}

void main() {
  test('só oferece o que existe, com a quantidade', () {
    final options = ClientListFilterOptions.of(
      clients: [
        _client('a', city: 'Pium', area: 80),
        _client('b', city: 'Pium', area: 700),
        _client('c'),
      ],
      culturasByClientId: const {
        'a': [_soja],
      },
      draft: const ClientListAdvancedFilters(),
    );

    expect(options.cities.map((o) => (o.value, o.count)), [('Pium|TO', 2)]);
    expect(options.culturas.map((o) => (o.value, o.count)), [
      (CulturaTipo.soja, 1),
    ]);
    expect(options.areas.map((o) => (o.value, o.count)), [
      (ClientListAreaRange.ate100, 1),
      (ClientListAreaRange.de500a2000, 1),
    ]);
  });

  test('opção marcada continua visível mesmo sem clientes', () {
    final options = ClientListFilterOptions.of(
      clients: [_client('a')],
      culturasByClientId: const {},
      draft: const ClientListAdvancedFilters(
        cityKeys: {'Pium|TO'},
        culturas: {CulturaTipo.milho},
        areaRange: ClientListAreaRange.ate100,
      ),
    );

    expect(options.cities.single.count, 0);
    expect(options.culturas.single.value, CulturaTipo.milho);
    expect(options.areas.single.value, ClientListAreaRange.ate100);
  });

  test('o botão diz quantos clientes vão aparecer', () {
    expect(clientListFilterResultLabel(0), 'Nenhum cliente com estes filtros');
    expect(clientListFilterResultLabel(1), 'Ver 1 cliente');
    expect(clientListFilterResultLabel(3), 'Ver 3 clientes');
  });

  testWidgets('sem dados, explica o próximo passo e não mostra grupos', (
    tester,
  ) async {
    await _abrir(tester, clients: [_client('a')]);

    expect(find.textContaining('Ainda não há o que filtrar'), findsOneWidget);
    for (final grupo in ['Cidade', 'Cultura', 'Área']) {
      expect(find.text(grupo), findsNothing);
    }
    expect(find.text('Ver 1 cliente'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('marcar atualiza o total, aplica e deixa o botão livre', (
    tester,
  ) async {
    final container = await _abrir(
      tester,
      clients: [
        _client('a', city: 'Pium'),
        _client('b', city: 'Palmas'),
      ],
    );
    expect(find.text('Ver 2 clientes'), findsOneWidget);
    expect(find.text('Limpar'), findsNothing);

    await tester.tap(find.text('Pium - TO · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Ver 1 cliente'), findsOneWidget);
    expect(find.text('Limpar'), findsOneWidget);

    // O botão flutuante do app ocupa esta faixa na base da tela.
    expect(
      tester.getRect(find.byType(SheetActionButton)).bottom,
      lessThanOrEqualTo(844 - kFabSafeArea),
    );

    await tester.tap(find.text('Ver 1 cliente'));
    await tester.pumpAndSettle();
    expect(container.read(clientAdvancedFiltersProvider).cityKeys, {'Pium|TO'});
    expect(find.text('Filtrar clientes'), findsNothing);
  });
}
