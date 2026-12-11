import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/i_marketing_case_repository.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/marketing_case_status.dart';
import 'package:soloforte_app/modules/marketing/infra/marketing_case_reports_lookup_adapter.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/planos/domain/plano_cache_unavailable_exception.dart';
import 'package:soloforte_app/modules/planos/presentation/providers/plano_providers.dart';

import '../../support/path_provider_test_bindings.dart';

final _adapterProvider = Provider<MarketingCaseReportsLookupAdapter>((ref) {
  return MarketingCaseReportsLookupAdapter(ref);
});

void main() {
  testWidgets(
    'publishDraftCase não bloqueia localmente quando plano indisponível',
    (tester) async {
      final draft = _draftCase('draft-1');
      final repo = _RecordingRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketingCaseRepositoryProvider.overrideWithValue(repo),
            planoAtivoProvider.overrideWith(
              (ref) async =>
                  throw const PlanoCacheUnavailableException(expired: true),
            ),
            marketingCasesProvider.overrideWith((ref) {
              final sync = ref.watch(marketingSyncServiceProvider);
              return _SeedNotifier(repo, sync, ref, [draft]);
            }),
          ],
          child: const MaterialApp(home: _PublishDraftHarness('draft-1')),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('ok'), findsOneWidget);
      expect(repo.saveCalls, 1);
    },
  );

  test(
    'HTML usa o vendedor do case e o perfil só quando o nome está vazio',
    () async {
      installPathProviderTestBindings();
      await initializeDateFormatting('pt_BR');
      final comNome = _draftCase(
        'com-nome',
        tipo: 'avaliacao',
        nomeVendedor: 'Carlos Souza',
      );
      final semNome = _draftCase('sem-nome', tipo: 'avaliacao');
      final container = ProviderContainer(
        overrides: [
          marketingCaseRepositoryProvider.overrideWithValue(_RecordingRepo()),
          marketingCasesProvider.overrideWith((ref) {
            final sync = ref.watch(marketingSyncServiceProvider);
            return _SeedNotifier(
              ref.read(marketingCaseRepositoryProvider),
              sync,
              ref,
              [comNome, semNome],
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      final adapter = container.read(_adapterProvider);
      final comVendedor = await adapter.buildExportBundle(
        'com-nome',
        fallbackConsultantName: 'Ana Perfil',
        fallbackConsultantRole: 'Consultor',
        consultantName: 'Ana Perfil',
      );
      final assinatura = comVendedor.html.substring(
        comVendedor.html.indexOf('class="sf-signature-name"'),
      );
      expect(assinatura, contains('Carlos Souza'));
      expect(comVendedor.html, isNot(contains('Ana Perfil')));

      final reserva = await adapter.buildExportBundle(
        'sem-nome',
        fallbackConsultantName: 'Ana Perfil',
        fallbackConsultantRole: 'Consultor',
        consultantName: 'Ana Perfil',
      );
      expect(
        reserva.html.substring(
          reserva.html.indexOf('class="sf-signature-name"'),
        ),
        contains('Ana Perfil'),
      );
    },
  );
}

class _PublishDraftHarness extends ConsumerStatefulWidget {
  const _PublishDraftHarness(this.caseId);

  final String caseId;

  @override
  ConsumerState<_PublishDraftHarness> createState() =>
      _PublishDraftHarnessState();
}

class _PublishDraftHarnessState extends ConsumerState<_PublishDraftHarness> {
  String label = 'pending';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final adapter = ref.read(_adapterProvider);
    final published = await adapter.publishDraftCase(context, widget.caseId);
    if (!mounted) return;
    setState(() => label = published ? 'ok' : 'blocked');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Text(label));
  }
}

MarketingCase _draftCase(
  String id, {
  String tipo = 'resultado',
  String? nomeVendedor,
}) {
  return MarketingCase.fromJson({
    'id': id,
    'tipo': tipo,
    if (nomeVendedor != null) 'nome_vendedor': nomeVendedor,
    'visibilidade': 'ouro',
    'lat': -10.2,
    'lng': -48.3,
    'localizacao_texto': 'Palmas, TO',
    'produtor_fazenda': 'Fazenda',
    'produto_utilizado': 'Produto',
    'status': MarketingCaseStatus.draft.toValue(),
    'ativo': true,
    'criado_em': '2026-06-05T12:00:00.000Z',
    'atualizado_em': '2026-06-05T12:00:00.000Z',
    'sync_status': 'local_only',
  });
}

class _SeedNotifier extends MarketingCasesNotifier {
  _SeedNotifier(
    super._repository,
    super._syncService,
    super._ref,
    List<MarketingCase> seed,
  ) {
    state = AsyncData(seed);
  }

  @override
  Future<void> load({bool forceSync = false}) async {}
}

class _RecordingRepo implements IMarketingCaseRepository {
  int saveCalls = 0;

  @override
  Future<MarketingCase> saveCase(MarketingCase marketingCase) async {
    saveCalls++;
    return marketingCase;
  }

  @override
  Future<List<MarketingCase>> fetchMarketingCases() async => const [];

  @override
  Future<List<MarketingCase>> getLocalCases() async => const [];

  @override
  Future<void> saveToCache(List<MarketingCase> cases) async {}

  @override
  Future<void> saveSingleToCache(MarketingCase marketingCase) async {}

  @override
  Future<MarketingCase> saveAsDraft(MarketingCase marketingCase) async =>
      marketingCase;

  @override
  Future<MarketingCase> getById(String id) async => throw UnimplementedError();

  @override
  Future<void> updateCase(MarketingCase marketingCase) async {}

  @override
  Future<MarketingCase> softDelete(String id) async =>
      throw UnimplementedError();
}
