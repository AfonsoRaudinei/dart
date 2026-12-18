import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_producer_invite_writer.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/clients_providers.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_report.dart';
import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer.dart';
import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer_provider.dart';
import 'package:soloforte_app/ui/components/shared_clients/shared_clients_section.dart';
import 'package:soloforte_app/ui/screens/map/layers/linked_consultant_field_layer.dart';

class _MaterializedWriter implements ISharedConsultantCadastroWriter {
  @override
  Future<String?> materialize(SharedConsultantCadastroPayload payload) async =>
      'local';

  @override
  Future<bool> alreadyMaterialized(String sourceClientId) async => true;

  @override
  Future<Set<String>> materializedSourceClientIds() async => {'cliente-1'};

  @override
  Future<String?> localClientIdForSource(String sourceClientId) async =>
      'local';

  @override
  Future<SharedCadastroNotice?> noticeForLocalClient(
    String localClientId,
  ) async => null;

  @override
  Future<void> markLeft(String sourceClientId) async {}
}

ProducerLinkedClient _client({
  ProducerShareSelection share = const ProducerShareSelection(),
  String? sharedBy = 'Consultor Dono',
  String? document = '000.000.000-00',
  List<ProducerLinkedOccurrence> occurrences = const [],
}) {
  return ProducerLinkedClient(
    link: ProducerClientLink(
      id: 'link-1',
      consultorUserId: 'dono',
      producerUserId: 'eu',
      clientId: 'cliente-1',
      status: 'active',
      expiresAt: DateTime(2030),
      usedAt: DateTime(2026),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      share: share,
    ),
    name: 'Cliente Compartilhado',
    phone: '63 90000-0000',
    email: 'cliente@exemplo.test',
    city: 'Pium',
    state: 'TO',
    farms: const [],
    reports: const [],
    occurrences: occurrences,
    document: document,
    sharedBy: sharedBy,
  );
}

Future<ProviderContainer> _abrir(
  WidgetTester tester,
  ProducerLinkedClient client,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        linkedConsultantMapClientsProvider.overrideWith(
          (ref) async => [client],
        ),
      ],
      child: const MaterialApp(home: Scaffold(body: SharedClientsSection())),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(SharedClientsSection)),
  );
}

void main() {
  testWidgets('cartão mostra o cliente e quem compartilhou', (tester) async {
    await _abrir(tester, _client());

    expect(find.text('Cliente Compartilhado'), findsOneWidget);
    expect(find.text('Pium - TO · 63 90000-0000'), findsOneWidget);
    expect(find.text('Compartilhado por Consultor Dono'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sem o nome do dono a etiqueta continua', (tester) async {
    await _abrir(tester, _client(sharedBy: null));

    expect(find.text('Compartilhado'), findsOneWidget);
  });

  testWidgets('segue a busca e some em Inativos', (tester) async {
    final container = await _abrir(tester, _client());

    container.read(clientSearchProvider.notifier).state = 'outro nome';
    await tester.pump();
    expect(find.text('Cliente Compartilhado'), findsNothing);

    container.read(clientSearchProvider.notifier).state = 'compart';
    await tester.pump();
    expect(find.text('Cliente Compartilhado'), findsOneWidget);

    container.read(clientFilterProvider.notifier).state = 'Inativos';
    await tester.pump();
    expect(find.text('Cliente Compartilhado'), findsNothing);
  });

  testWidgets('ficha mostra identificação e só o que foi liberado', (
    tester,
  ) async {
    await _abrir(
      tester,
      _client(
        share: const ProducerShareSelection(occurrences: false, reports: false),
      ),
    );
    await tester.tap(find.text('Cliente Compartilhado'));
    await tester.pumpAndSettle();

    expect(find.text('Identificação'), findsOneWidget);
    expect(find.text('000.000.000-00'), findsOneWidget);
    expect(find.text('cliente@exemplo.test'), findsOneWidget);
    // Recolhida: a contagem fica à vista e a lista só abre no toque.
    expect(find.text('Fazendas e talhões (0)'), findsOneWidget);
    expect(find.textContaining('Nenhuma fazenda'), findsNothing);
    await tester.tap(find.text('Fazendas e talhões (0)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nenhuma fazenda'), findsOneWidget);
    expect(find.textContaining('Ocorrências'), findsNothing);
    expect(find.textContaining('Relatórios'), findsNothing);
    expect(find.text('Sair da lista'), findsOneWidget);
    for (final acao in ['Editar', 'Excluir']) {
      expect(find.text(acao), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  test('sem relatórios liberados não há relatório das ocorrências', () {
    final ocorrencias = [
      ProducerLinkedOccurrence(
        id: 'occ',
        title: 'Lagarta',
        createdAt: DateTime(2026, 11, 30),
      ),
    ];

    expect(
      linkedReportsToShow(
        _client(
          share: const ProducerShareSelection(reports: false),
          occurrences: ocorrencias,
        ),
      ),
      isEmpty,
    );
    expect(
      linkedReportsToShow(_client(occurrences: ocorrencias)),
      hasLength(1),
    );
  });

  testWidgets('cadastro já copiado some da seção compartilhada', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          linkedConsultantMapClientsProvider.overrideWith(
            (ref) async => [_client()],
          ),
          sharedConsultantCadastroWriterProvider.overrideWith(
            (ref) => _MaterializedWriter(),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: SharedClientsSection())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cliente Compartilhado'), findsNothing);
  });

  test('mapa abre a cópia do talhão compartilhado', () {
    final uri = Uri.parse(
      linkedFieldMapLocation(
        fieldId: 'talhao',
        farmId: 'fazenda',
        clientId: 'cliente-1',
        ndvi: true,
      ),
    );

    expect(uri.queryParameters, {
      'modo': 'vinculo',
      'drawingId': 'talhao',
      'fazendaId': 'fazenda',
      'clienteId': 'cliente-1',
      'ndvi': '1',
    });
  });
}
