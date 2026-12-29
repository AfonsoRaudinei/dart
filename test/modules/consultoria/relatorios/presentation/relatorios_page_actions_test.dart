import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/presentation/relatorio_detail_screen.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/presentation/relatorio_form_screen.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/html_templates/html_report_viewer.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup_provider.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/core/contracts/i_marketing_case_reports_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/marketing_case_reports_list_provider.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_repository.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_creation_sheet.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/models/relatorio_status.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/presentation/relatorios_page.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/providers/relatorio_combinado_providers.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/providers/relatorio_providers.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/providers/relatorio_repository_provider.dart'
    as publish_repo;
import 'package:soloforte_app/modules/consultoria/relatorios/models/visit_session_snapshot.dart';
import 'package:soloforte_app/modules/consultoria/quick_photo/presentation/providers/quick_photo_list_provider.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/i_marketing_case_repository.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/infra/marketing_case_reports_lookup_adapter.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/presentation/providers/plano_providers.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/domain/entities/user_profile.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';

import '../../helpers/consultoria_test_factories.dart';
import '../../helpers/fake_relatorio_combinado_repository.dart';
import '../../helpers/fake_relatorio_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('pt_BR');
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
  });

  testWidgets('ações reais de relatório publicam e excluem', (
    tester,
  ) async {
    final relatorioRepository = FakeRelatorioRepository();
    relatorioRepository.seed([
      makeRelatorio(
        id: 'rel-delete',
        farmName: 'Fazenda Excluir',
        status: RelatorioStatus.pendente_revisao,
      ),
      makeRelatorio(
        id: 'rel-draft',
        farmName: 'Fazenda Rascunho',
        status: RelatorioStatus.pendente_revisao,
      ),
    ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: FakeOccurrenceRepository(),
      useVisitPushRouter: true,
    );

    await _selectSegment(tester, 'Visitas');
    expect(find.text('Relatórios de Visita'), findsOneWidget);
    expect(find.text('Fazenda Excluir'), findsWidgets);
    expect(find.text('Fazenda Rascunho'), findsWidgets);

    await _openReportCardByTitle(tester, 'Fazenda Excluir', fullSettle: false);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byType(RelatorioDetailScreen).evaluate().isNotEmpty) break;
    }
    expect(find.byType(RelatorioDetailScreen), findsOneWidget);
    await tester.runAsync(() async {
      final container = ProviderScope.containerOf(
        tester.element(find.byType(RelatorioDetailScreen)),
      );
      await container
          .read(relatorioNotifierProvider.notifier)
          .softDelete('rel-delete');
    });
    final router = GoRouter.of(tester.element(find.byType(RelatoriosScreen)));
    router.go(AppRoutes.reports);
    await _pumpActionFrame(tester);
    await _selectSegment(tester, 'Visitas', fullSettle: false);
    expect(relatorioRepository.get('rel-delete')?.deletedAt, isNotNull);
    await _openReportCardByTitle(tester, 'Fazenda Rascunho', fullSettle: false);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('PUBLICAR RELATÓRIO').evaluate().isNotEmpty) break;
    }
    expect(find.byType(RelatorioDetailScreen), findsOneWidget);
    expect(find.text('Relatório não encontrado.'), findsNothing);
    expect(find.text('Rascunho'), findsWidgets);
    final publishFinder = find.text('PUBLICAR RELATÓRIO');
    final scrollable = _verticalScrollable();
    if (scrollable.evaluate().isNotEmpty) {
      await tester.scrollUntilVisible(
        publishFinder,
        400,
        scrollable: scrollable.first,
      );
    }
    await tester.ensureVisible(publishFinder);
    expect(publishFinder, findsOneWidget);
    await tester.tap(publishFinder);
    await _pumpActionFrame(tester);
    expect(find.text('Publicar relatório'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Publicar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Relatórios de Visita'), findsOneWidget);

    expect(
      relatorioRepository.get('rel-draft')?.status,
      RelatorioStatus.publicado,
    );
    expect(
      relatorioRepository.get('rel-draft')?.syncStatus,
      RelatorioSyncStatus.pending_sync,
    );
    expect(find.text('Fazenda Rascunho'), findsWidgets);
  });

  testWidgets('ações reais de ocorrência confirmam e excluem logicamente', (
    tester,
  ) async {
    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-1',
          type: 'Média',
          description: 'Insetos no baixeiro',
          category: 'insetos',
          status: 'draft',
          createdAt: DateTime.utc(2026, 6, 3, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: occurrenceRepository,
    );

    await _selectSegment(tester, 'Ocorrências');
    expect(find.text('Ocorrências Registradas'), findsOneWidget);
    expect(find.textContaining('Insetos'), findsWidgets);
    expect(find.text('Urgência: Média'), findsOneWidget);

    await _openReportCardByTitle(tester, 'Insetos');
    expect(find.byTooltip('Confirmar'), findsOneWidget);
    await _tapViewerToolbar(tester, 'Confirmar');
    expect(find.text('Confirmar ocorrência?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await _pumpActionFrame(tester);

    expect(occurrenceRepository.get('occ-1')?.status, 'confirmed');
    expect(find.text('Confirmada'), findsWidgets);

    await _openReportCardByTitle(tester, 'Insetos');
    await _tapViewerToolbar(tester, 'Excluir');
    expect(find.text('Excluir ocorrência?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
    await _pumpActionFrame(tester);

    expect(occurrenceRepository.get('occ-1')?.syncStatus, 'deleted');
    expect(
      find.textContaining('Nenhuma ocorrência ainda.'),
      findsOneWidget,
    );
  });

  testWidgets('editar ocorrência pelo viewer faz backfill do talhão do pin', (
    tester,
  ) async {
    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-field',
          type: 'Média',
          description: 'Insetos no baixeiro',
          category: 'insetos',
          status: 'draft',
          lat: -10.72,
          long: -48.38,
          createdAt: DateTime.utc(2026, 6, 3, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: occurrenceRepository,
      extraOverrides: [
        iFieldLookupProvider.overrideWithValue(_PinFieldLookup()),
        iFarmLookupProvider.overrideWithValue(_NoFarmLookup()),
      ],
    );

    await _selectSegment(tester, 'Ocorrências');
    await _openReportCardByTitle(tester, 'Insetos');
    await _tapViewerToolbar(tester, 'Editar');
    await _pumpActionFrame(tester);

    expect(find.text('Talhão 3'), findsOneWidget);
    // Salvar fica no fim do formulário e rola junto com ele.
    await tester.scrollUntilVisible(
      find.text('Salvar alterações'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(OccurrenceCreationSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Salvar alterações'));
    await _pumpActionFrame(tester);

    final saved = occurrenceRepository.get('occ-field')!;
    expect(saved.fieldId, 'field-3');
    expect(saved.status, 'draft');
    expect(saved.lat, -10.72);
    expect(saved.long, -48.38);
  });

  testWidgets('exibe UI dedicada: Marketing=Publicações, Consolidados e Ocorrências', (
    tester,
  ) async {
    final relatorioRepository = FakeRelatorioRepository();
    relatorioRepository.seed([
      makeRelatorio(
        id: 'rel-consolidated',
        farmName: 'Fazenda Consolidada',
        status: RelatorioStatus.publicado,
      ).copyWith(
        talhoes: const [
          TalhaoVisitado(
            talhaoId: 'talhao-1',
            nomeTalhao: 'Talhao Norte',
            areaHectares: 42,
            cultura: 'Soja',
            safra: '2025/26',
          ),
        ],
      ),
    ]);

    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-consolidated',
          type: 'Baixa',
          description: 'Ocorrência consolidada',
          category: 'daninhas',
          status: 'confirmed',
          clientId: 'cli-test-1',
          createdAt: DateTime.utc(2026, 6, 4, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: occurrenceRepository,
      marketingCases: [_marketingCase()],
    );

    await _selectSegment(tester, 'Ocorrências');
    expect(find.text('Lista de Ocorrências'), findsOneWidget);
    expect(find.text('Exportar lista'), findsOneWidget);

    await _selectSegment(tester, 'Marketing');
    expect(find.text('Relatórios do produtor'), findsNothing);
    expect(find.text('Lista de Ocorrências'), findsNothing);
    expect(find.text('Resultado'), findsWidgets);
    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);
    expect(find.text('Relatórios Consolidados'), findsNothing);

    await _selectSegment(tester, 'Consolidados');
    expect(find.text('Relatórios Consolidados'), findsOneWidget);
    expect(find.text('Resumo da Propriedade'), findsOneWidget);
    expect(find.text('Histórico de Visitas'), findsOneWidget);
    expect(find.textContaining('Combinar relatórios'), findsOneWidget);
    expect(find.text('Marque 2 ou mais para combinar'), findsOneWidget);
    expect(find.text('Relatório combinado'), findsNothing);
    expect(find.text('Toque para abrir'), findsNothing);
    expect(find.text('Lista de Ocorrências'), findsNothing);

    // OCULTO — 17/08/2026
    // Segmento Mídia suspenso temporariamente.
    // Fotos agora pertencem a cases de marketing.
    // Reativar quando relatório HTML de marketing estiver pronto.
    // await _selectSegment(tester, 'Mídia');
    // expect(find.text('Fotos da visita'), findsOneWidget);
    // expect(
    //   find.text('Nenhuma foto registrada. Use o botão + no mapa.'),
    //   findsOneWidget,
    // );
    // expect(find.text('Todas'), findsOneWidget);
    // expect(find.text('Foto rápida'), findsWidgets);
    // expect(find.text('Inversão vegetal'), findsOneWidget);
    // expect(find.text('Órfãs'), findsOneWidget);

    await _selectSegment(tester, 'Consolidados');
    await _openReportCardByTitle(tester, 'Resumo da Propriedade');
    expect(find.text('Pré-visualização HTML'), findsOneWidget);
    expect(find.byTooltip('Exportar'), findsOneWidget);
    expect(find.byTooltip('Excluir'), findsNothing);
  });

  group('consolidados não expõem UUID', () {
    const currentAgronomistUuid = '3f2b8c1e-9a4d-4e6f-8b7a-1c2d3e4f5a6b';
    const otherAgronomistUuid = '7d6c5b4a-3e2f-4a1b-9c8d-0e1f2a3b4c5d';
    const talhaoUuid = 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d';

    final profile = UserProfile(
      id: currentAgronomistUuid,
      email: 'ana@soloforte.test',
      fullName: 'Ana Agrônoma',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    FakeRelatorioRepository seededRepository() {
      return FakeRelatorioRepository()
        ..seed([
          makeRelatorio(
            id: 'rel-current',
            agronomistId: currentAgronomistUuid,
            farmName: 'Fazenda Atual',
            status: RelatorioStatus.publicado,
          ).copyWith(
            talhoes: const [
              TalhaoVisitado(
                talhaoId: talhaoUuid,
                nomeTalhao: 'Talhao Norte',
                areaHectares: 42,
                cultura: 'Soja',
                safra: '2025/26',
              ),
            ],
          ),
          makeRelatorio(
            id: 'rel-other',
            agronomistId: otherAgronomistUuid,
            farmName: 'Fazenda Outra',
            status: RelatorioStatus.publicado,
          ),
        ]);
    }

    testWidgets('histórico usa nome do consultor e omite UUID do agrônomo', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        relatorioRepository: seededRepository(),
        occurrenceRepository: FakeOccurrenceRepository(),
        profileOverride: profile,
      );

      await _selectSegment(tester, 'Consolidados');
      await _openReportCardByTitle(tester, 'Histórico de Visitas');

      final viewer = tester.widget<HtmlReportViewer>(
        find.byType(HtmlReportViewer),
      );
      final timelineCaptionsWithName = RegExp(
        r'class="sf-caption">[^<]*Ana Agrônoma',
      ).allMatches(viewer.htmlContent);
      expect(timelineCaptionsWithName, hasLength(1));
      expect(viewer.htmlContent, isNot(contains(currentAgronomistUuid)));
      expect(viewer.htmlContent, isNot(contains(otherAgronomistUuid)));
    });

    testWidgets('resumo da propriedade não usa UUID do talhão como código', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        relatorioRepository: seededRepository(),
        occurrenceRepository: FakeOccurrenceRepository(),
        profileOverride: profile,
      );

      await _selectSegment(tester, 'Consolidados');
      await _openReportCardByTitle(tester, 'Resumo da Propriedade');

      final viewer = tester.widget<HtmlReportViewer>(
        find.byType(HtmlReportViewer),
      );
      expect(viewer.htmlContent, contains('Talhao Norte'));
      expect(viewer.htmlContent, isNot(contains(talhaoUuid)));
      expect(viewer.htmlContent, isNot(contains('Código')));
      expect(viewer.csvData, contains('Talhao Norte'));
      expect(viewer.csvData, isNot(contains(talhaoUuid)));
      final fields = viewer.jsonData!['fields'] as List;
      expect(
        fields.map((field) => (field as Map)['codigo']),
        everyElement(isEmpty),
      );
    });
  });

  testWidgets(
    'resumo da propriedade fica disponível mesmo sem talhões separados',
    (tester) async {
      final relatorioRepository = FakeRelatorioRepository();
      relatorioRepository.seed([
        makeRelatorio(
          id: 'rel-farm-only',
          farmName: 'Fazenda sem Talhão',
          status: RelatorioStatus.publicado,
        ),
      ]);

      await _pumpScreen(
        tester,
        relatorioRepository: relatorioRepository,
        occurrenceRepository: FakeOccurrenceRepository(),
      );

      await _selectSegment(tester, 'Consolidados');

      expect(find.text('Resumo da Propriedade'), findsOneWidget);
      expect(find.text('1 propriedade, 0 talhões'), findsOneWidget);
      expect(find.text('Disponível'), findsNothing);
      expect(find.text('Vazio'), findsNothing);
    },
  );

  testWidgets('visita sem fazenda não conta como propriedade', (tester) async {
    final relatorioRepository = FakeRelatorioRepository()
      ..seed([
        makeRelatorio(
          id: 'rel-sem-fazenda',
          farmName: 'Fazenda não identificada',
          status: RelatorioStatus.publicado,
        ),
        makeRelatorio(
          id: 'rel-com-fazenda',
          farmName: 'Fazenda Sul',
          status: RelatorioStatus.publicado,
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: FakeOccurrenceRepository(),
    );

    await _selectSegment(tester, 'Consolidados');

    expect(find.text('1 propriedade, 0 talhões'), findsOneWidget);
  });

  testWidgets('resumo da propriedade conta o talhão onde caem as ocorrências', (
    tester,
  ) async {
    final relatorioRepository = FakeRelatorioRepository()
      ..seed([
        makeRelatorio(
          id: 'rel-sem-talhao',
          farmName: 'Fazenda Sul',
          status: RelatorioStatus.publicado,
        ),
      ]);
    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-no-talhao',
          type: 'Média',
          description: 'Insetos no baixeiro',
          category: 'insetos',
          status: 'draft',
          clientId: 'cli-test-1',
          lat: -10.72,
          long: -48.38,
          createdAt: DateTime.utc(2026, 6, 3, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: occurrenceRepository,
      extraOverrides: [
        iFieldLookupProvider.overrideWithValue(_FarmFieldLookup()),
        iFarmLookupProvider.overrideWithValue(_OneFarmLookup()),
      ],
    );

    await _selectSegment(tester, 'Consolidados');

    expect(find.text('1 propriedade, 1 talhão'), findsOneWidget);
  });

  testWidgets('ocorrência com snake_case exibe label legível', (tester) async {
    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-snake',
          type: 'Média',
          description: 'Ervas',
          category: 'ervas_daninhas',
          status: 'draft',
          clientId: 'cli-test-1',
          createdAt: DateTime.utc(2026, 6, 20, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: occurrenceRepository,
    );

    await _selectSegment(tester, 'Ocorrências');
    expect(find.textContaining('Ervas Daninhas'), findsOneWidget);
    expect(find.text('ervas_daninhas'), findsNothing);
  });

  testWidgets('filtro de marketing cases por tipo na aba Marketing', (
    tester,
  ) async {
    final marketingRepo = FakeMarketingCaseRepository([
      _marketingCase(id: 'mkt-resultado', tipo: 'resultado'),
      _marketingCase(
        id: 'mkt-antes',
        tipo: 'antes_depois',
        produtorFazenda: 'Produtor Antes Depois',
      ),
    ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: FakeOccurrenceRepository(),
      marketingRepository: marketingRepo,
    );

    await _selectSegment(tester, 'Marketing');

    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);
    expect(find.text('Produtor Antes Depois'), findsOneWidget);

    await _pickMarketingFilter(tester, 'relatorios_filter_tipo', 'Resultado');

    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);
    expect(find.text('Produtor Antes Depois'), findsNothing);

    // Status e tipo são filtros distintos; este é o de tipo.
    await _pickMarketingFilter(tester, 'relatorios_filter_tipo', 'Todos');

    expect(find.text('Produtor Antes Depois'), findsOneWidget);
  });

  testWidgets('exclusão de marketing case remove card após confirmação', (
    tester,
  ) async {
    final marketingRepo = FakeMarketingCaseRepository([
      _marketingCase(id: 'mkt-delete'),
    ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: FakeOccurrenceRepository(),
      marketingRepository: marketingRepo,
    );

    await _selectSegment(tester, 'Marketing');

    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);

    await _openReportCardByTitle(tester, 'Produtor Teste - Fazenda Marketing');
    await _tapViewerToolbar(tester, 'Excluir');
    expect(find.text('Excluir publicação?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
    await tester.pumpAndSettle();

    expect(find.text('Produtor Teste - Fazenda Marketing'), findsNothing);
    expect(marketingRepo.cases.first.deletadoEm, isNotNull);
    expect(marketingRepo.cases.first.ativo, isFalse);
  });

  testWidgets('cancelar exclusão de marketing case mantém o card', (
    tester,
  ) async {
    final marketingRepo = FakeMarketingCaseRepository([
      _marketingCase(id: 'mkt-keep'),
    ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: FakeOccurrenceRepository(),
      marketingRepository: marketingRepo,
    );

    await _selectSegment(tester, 'Marketing');

    await _openReportCardByTitle(tester, 'Produtor Teste - Fazenda Marketing');
    await _tapViewerToolbar(tester, 'Excluir');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(marketingRepo.cases.first.deletadoEm, isNull);
    expect(find.byTooltip('Excluir'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);
  });

  testWidgets('consolidados na aba Consolidados não exibem opção Excluir', (
    tester,
  ) async {
    final relatorioRepository = FakeRelatorioRepository();
    relatorioRepository.seed([
      makeRelatorio(
        id: 'rel-menu',
        farmName: 'Fazenda Menu',
        status: RelatorioStatus.publicado,
      ),
    ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: FakeOccurrenceRepository(),
    );

    await _selectSegment(tester, 'Consolidados');
    await _openReportCardByTitle(tester, 'Resumo da Propriedade');

    expect(find.text('Pré-visualização HTML'), findsOneWidget);
    expect(find.byTooltip('Exportar'), findsOneWidget);
    expect(find.byTooltip('Excluir'), findsNothing);
  });

  testWidgets('consolidados exige seleção de produtor com múltiplos clientes', (
    tester,
  ) async {
    final relatorioRepository = FakeRelatorioRepository();
    relatorioRepository.seed([
      makeRelatorio(
        id: 'rel-a',
        clientId: 'cli-a',
        farmName: 'Fazenda A',
        status: RelatorioStatus.publicado,
      ),
      makeRelatorio(
        id: 'rel-b',
        clientId: 'cli-b',
        farmName: 'Fazenda B',
        status: RelatorioStatus.publicado,
      ),
    ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: FakeOccurrenceRepository(),
    );

    await _selectSegment(tester, 'Consolidados');

    expect(
      find.text(
        'Escolha o produtor.',
      ),
      findsOneWidget,
    );
    expect(find.text('Vazio'), findsNothing);

    await tester.tap(find.byKey(const Key('sheet_client_search')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produtor A · 1 registro').last);
    await tester.pumpAndSettle();

    expect(find.text('Resumo da Propriedade'), findsOneWidget);
    expect(find.text('1 visita'), findsOneWidget);
    expect(find.text('Disponível'), findsNothing);
    expect(find.text('Fazenda B'), findsNothing);
  });

  testWidgets('Consolidados combina visita e ocorrência e desfaz seleção', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final relatorioRepository = FakeRelatorioRepository();
    relatorioRepository.seed([
      makeRelatorio(
        id: 'rel-combo',
        farmName: 'Fazenda Combo',
        status: RelatorioStatus.publicado,
      ),
    ]);
    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-combo',
          type: 'Baixa',
          description: 'Combo occ',
          category: 'daninhas',
          status: 'confirmed',
          clientId: 'cli-test-1',
          createdAt: DateTime.utc(2026, 6, 4, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: occurrenceRepository,
    );

    await _selectSegment(tester, 'Consolidados');
    expect(find.textContaining('Combinar relatórios'), findsOneWidget);
    expect(find.text('Fazenda Combo'), findsWidgets);
    expect(find.text('Ervas Daninhas'), findsOneWidget);
    // Nada vem marcado: o consultor escolhe o que entra.
    expect(find.text('0 marcados'), findsOneWidget);

    await tester.tap(find.text('Marcar todos'));
    await tester.pumpAndSettle();
    expect(find.text('2 marcados'), findsOneWidget);
    expect(find.text('Combinar 2 em um relatório'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ocorrencia:occ-combo')));
    await tester.pumpAndSettle();
    expect(find.text('1 marcado'), findsOneWidget);

    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(find.text('2 marcados'), findsOneWidget);

    await _tapCombinar(tester);
    expect(find.text('Combinado salvo'), findsOneWidget);
    await tester.pumpAndSettle();
    // O combinado salvo se chama pelo período, não pelo dia em que foi salvo.
    expect(find.textContaining('Combinado ·'), findsNothing);
    expect(find.textContaining('2 relatórios · salvo em'), findsOneWidget);

    await _openSavedCombined(tester);
    expect(find.text('Pré-visualização HTML'), findsOneWidget);
    final viewer = tester.widget<HtmlReportViewer>(
      find.byType(HtmlReportViewer),
    );
    expect('class="sf-letterhead"'.allMatches(viewer.htmlContent).length, 1);
    expect(viewer.htmlContent, contains('data-kind="visita"'));
    expect(viewer.htmlContent, contains('data-kind="ocorrencia"'));
    expect(viewer.jsonData?['packVersion'], 1);
    expect(viewer.jsonData?['capitulos'], isA<List>());
    final capitulos = viewer.jsonData!['capitulos'] as List;
    expect(capitulos.first['anchorId'], 'capitulo-1');
    expect(viewer.jsonData?['combinadoId'], isNotNull);
  });

  testWidgets('combinado salvo tira a ocorrência e mantém a fonte', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final relatorioRepository = FakeRelatorioRepository();
    relatorioRepository.seed([
      makeRelatorio(
        id: 'rel-combo',
        farmName: 'Fazenda Combo',
        status: RelatorioStatus.publicado,
      ),
    ]);
    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-combo',
          type: 'Baixa',
          description: 'Combo occ',
          category: 'daninhas',
          status: 'confirmed',
          clientId: 'cli-test-1',
          createdAt: DateTime.utc(2026, 6, 4, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: relatorioRepository,
      occurrenceRepository: occurrenceRepository,
    );

    await _selectSegment(tester, 'Consolidados');
    await _tapCombinar(tester);
    await tester.pumpAndSettle();
    await _openSavedCombined(tester);

    expect(find.byTooltip('Sumário'), findsOneWidget);
    await _tapViewerToolbar(tester, 'Sumário');
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byKey(const ValueKey('tirar-ocorrencia:occ-combo')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Sai só desta combinação.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Tirar'));
    await tester.pumpAndSettle();

    final viewer = tester.widget<HtmlReportViewer>(
      find.byType(HtmlReportViewer),
    );
    expect(viewer.htmlContent, isNot(contains('data-kind="ocorrencia"')));
    expect(viewer.htmlContent, contains('data-kind="visita"'));

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ocorrencia:occ-combo')), findsOneWidget);
    expect(find.text('Ervas Daninhas'), findsOneWidget);
  });

  testWidgets(
    'Consolidados seleciona ocorrência que chega após visita no async',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final relatorioRepository = FakeRelatorioRepository();
      relatorioRepository.seed([
        makeRelatorio(
          id: 'rel-async-occ',
          farmName: 'Fazenda Async',
          status: RelatorioStatus.publicado,
        ),
      ]);
      final delayedOccurrence = Occurrence(
        id: 'occ-async',
        type: 'Baixa',
        description: 'Chegou depois',
        category: 'daninhas',
        status: 'confirmed',
        clientId: 'cli-test-1',
        createdAt: DateTime.utc(2026, 6, 5, 12),
      );
      final occurrencesCompleter = Completer<List<Occurrence>>();

      await _pumpScreen(
        tester,
        relatorioRepository: relatorioRepository,
        occurrenceRepository: FakeOccurrenceRepository(),
        pumpSettle: false,
        extraOverrides: [
          occurrencesListProvider.overrideWith(
            (ref) => occurrencesCompleter.future,
          ),
        ],
      );

      await tester.tap(find.text('Consolidados').first);
      await _pumpActionFrame(tester);
      expect(find.text('0 marcados'), findsOneWidget);
      expect(find.text('Ervas Daninhas'), findsNothing);

      occurrencesCompleter.complete([delayedOccurrence]);
      await tester.pumpAndSettle();

      // A ocorrência que chega depois entra na lista, sem marcar sozinha.
      expect(find.text('Ervas Daninhas'), findsOneWidget);
      expect(find.text('0 marcados'), findsOneWidget);
    },
  );

  testWidgets('ocorrências exige seleção de produtor com múltiplos clientes', (
    tester,
  ) async {
    final occurrenceRepository = FakeOccurrenceRepository()
      ..seed([
        Occurrence(
          id: 'occ-a',
          type: 'Baixa',
          description: 'Produtor A',
          category: 'daninhas',
          status: 'confirmed',
          clientId: 'cli-a',
          createdAt: DateTime.utc(2026, 6, 4, 12),
        ),
        Occurrence(
          id: 'occ-b',
          type: 'Alta',
          description: 'Produtor B',
          category: 'pragas',
          status: 'confirmed',
          clientId: 'cli-b',
          createdAt: DateTime.utc(2026, 6, 5, 12),
        ),
      ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: occurrenceRepository,
    );

    await _selectSegment(tester, 'Ocorrências');

    expect(find.text('Buscar produtor'), findsOneWidget);
    expect(find.text('Lista de Ocorrências'), findsNothing);
    expect(find.text('Exportar lista'), findsNothing);

    await tester.tap(find.byKey(const Key('sheet_client_search')));
    await tester.pumpAndSettle();
    expect(find.text('Produtor A · 1 registro'), findsOneWidget);
    expect(find.text('Produtor B · 1 registro'), findsOneWidget);

    await tester.tap(find.text('Produtor A · 1 registro').last);
    await tester.pumpAndSettle();

    expect(find.text('Lista de Ocorrências'), findsOneWidget);
    expect(find.text('Exportar lista'), findsOneWidget);
    expect(find.text('1 ocorrência(s)'), findsOneWidget);
    expect(find.text('Produtor A · 1 registro'), findsOneWidget);
    expect(find.text('Produtor B · 1 registro'), findsNothing);
  });

  testWidgets(
    'Marketing exibe seletor de produtor só com ocorrências (sem cases)',
    (tester) async {
      final occurrenceRepository = FakeOccurrenceRepository()
        ..seed([
          Occurrence(
            id: 'occ-a',
            type: 'Baixa',
            description: 'Produtor A',
            category: 'daninhas',
            status: 'confirmed',
            clientId: 'cli-a',
            createdAt: DateTime.utc(2026, 6, 4, 12),
          ),
          Occurrence(
            id: 'occ-b',
            type: 'Alta',
            description: 'Produtor B',
            category: 'pragas',
            status: 'confirmed',
            clientId: 'cli-b',
            createdAt: DateTime.utc(2026, 6, 5, 12),
          ),
        ]);

      await _pumpScreen(
        tester,
        relatorioRepository: FakeRelatorioRepository(),
        occurrenceRepository: occurrenceRepository,
        marketingCases: const [],
      );

      await _selectSegment(tester, 'Marketing');

      expect(
        find.text('Escolha o produtor.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sheet_client_search')), findsOneWidget);
      expect(find.text('Lista de Ocorrências'), findsNothing);

      await tester.tap(find.byKey(const Key('sheet_client_search')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Produtor A · 1 registro').last);
      await tester.pumpAndSettle();

      expect(find.text('Nenhum case para este produtor.'), findsOneWidget);
      expect(find.text('Lista de Ocorrências'), findsNothing);
      expect(find.text('Ervas Daninhas'), findsNothing);
      expect(find.text('Insetos'), findsNothing);
    },
  );

  testWidgets('Marketing lista marketing case não gerado (rascunho)', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: FakeOccurrenceRepository(),
      marketingCases: [
        _marketingCase(id: 'mkt-published'),
        _marketingCase(
          id: 'mkt-draft',
          produtorFazenda: 'Case não gerado',
          status: 'draft',
        ),
      ],
    );

    await _selectSegment(tester, 'Marketing');

    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);
    expect(find.text('Case não gerado'), findsOneWidget);
    expect(find.text('Rascunho'), findsWidgets);
    expect(find.text('Publicado'), findsWidgets);
  });

  testWidgets('publicação em Marketing: Publicar draft exibe snackbar de sucesso', (
    tester,
  ) async {
    final marketingRepo = FakeMarketingCaseRepository([
      _marketingCase(
        id: 'mkt-draft-publish',
        produtorFazenda: 'Case para publicar',
        status: 'draft',
      ),
    ]);

    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: FakeOccurrenceRepository(),
      marketingRepository: marketingRepo,
      planoOverride: UserPlan.free(userId: 'test-user').copyWith(
        id: 'plan-ouro',
        plano: PlanoTipo.ouro,
      ),
    );

    await _selectSegment(tester, 'Marketing');
    await _openReportCardByTitle(tester, 'Case para publicar');
    expect(find.byTooltip('Publicar'), findsOneWidget);

    await _tapViewerToolbar(tester, 'Publicar');
    expect(find.text('Colocar no seu mapa?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Publicar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('O pin ficou no seu mapa.'), findsOneWidget);
    expect(
      marketingRepo.cases.single.status.toValue(),
      'published',
    );
  });

  testWidgets('publicação em Marketing não oferece Compartilhar pack', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: FakeOccurrenceRepository(),
      marketingCases: [_marketingCase()],
    );

    await _selectSegment(tester, 'Marketing');
    await _openReportCardByTitle(tester, 'Produtor Teste - Fazenda Marketing');

    expect(find.text('Compartilhar pack'), findsNothing);
    expect(find.byTooltip('Editar'), findsOneWidget);
  });

  testWidgets('filtro status Publicados oculta rascunhos e Rascunhos oculta publicados', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      relatorioRepository: FakeRelatorioRepository(),
      occurrenceRepository: FakeOccurrenceRepository(),
      marketingCases: [
        _marketingCase(id: 'mkt-published'),
        _marketingCase(
          id: 'mkt-draft-filter',
          produtorFazenda: 'Somente rascunho',
          status: 'draft',
        ),
      ],
    );

    await _selectSegment(tester, 'Marketing');
    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);
    expect(find.text('Somente rascunho'), findsOneWidget);

    await _pickMarketingFilter(tester, 'relatorios_filter_status', 'Rascunhos');
    expect(find.text('Somente rascunho'), findsOneWidget);
    expect(find.text('Produtor Teste - Fazenda Marketing'), findsNothing);

    await _pickMarketingFilter(tester, 'relatorios_filter_status', 'Publicados');
    expect(find.text('Produtor Teste - Fazenda Marketing'), findsOneWidget);
    expect(find.text('Somente rascunho'), findsNothing);
  });

  testWidgets(
    'publicação em Marketing no limite exibe sheet de planos e mantém draft',
    (tester) async {
      final marketingRepo = FakeMarketingCaseRepository([
        _marketingCase(id: 'mkt-p1'),
        _marketingCase(id: 'mkt-p2'),
        _marketingCase(id: 'mkt-p3'),
        _marketingCase(id: 'mkt-p4'),
        _marketingCase(id: 'mkt-p5'),
        _marketingCase(
          id: 'mkt-draft-limit',
          produtorFazenda: 'Draft no limite',
          status: 'draft',
        ),
      ]);

      await _pumpScreen(
        tester,
        relatorioRepository: FakeRelatorioRepository(),
        occurrenceRepository: FakeOccurrenceRepository(),
        marketingRepository: marketingRepo,
        planoOverride: UserPlan.free(userId: 'test-user'),
      );

      await _selectSegment(tester, 'Marketing');
      await _pickMarketingFilter(
        tester,
        'relatorios_filter_status',
        'Rascunhos',
      );
      await _openReportCardByTitle(tester, 'Draft no limite');
      await _tapViewerToolbar(tester, 'Publicar');
      expect(find.text('Colocar no seu mapa?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Publicar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Limite de publicações atingido'), findsOneWidget);
      expect(
        marketingRepo.cases.singleWhere((c) => c.id == 'mkt-draft-limit').status
            .toValue(),
        'draft',
      );

      await tester.tap(find.text('Ok, entendi'));
      await tester.pumpAndSettle();
    },
  );
}

/// Abre a pílula de filtro de Marketing e escolhe a opção pelo rótulo.
Future<void> _pickMarketingFilter(
  WidgetTester tester,
  String pillKey,
  String optionLabel,
) async {
  await tester.tap(find.byKey(Key(pillKey)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(optionLabel).last);
  await tester.pumpAndSettle();
}

Future<void> _selectSegment(
  WidgetTester tester,
  String label, {
  bool fullSettle = true,
}) async {
  await tester.tap(find.text(label).first);
  if (fullSettle) {
    await tester.pumpAndSettle();
  } else {
    await _pumpActionFrame(tester);
  }
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required FakeRelatorioRepository relatorioRepository,
  required FakeOccurrenceRepository occurrenceRepository,
  FakeMarketingCaseRepository? marketingRepository,
  List<MarketingCase>? marketingCases,
  UserPlan? planoOverride,
  UserProfile? profileOverride,
  List<Override> extraOverrides = const [],
  bool pumpSettle = true,
  bool useVisitPushRouter = false,
}) async {
  final overrides = <Override>[
    htmlReportViewerBodyBuilderProvider.overrideWithValue(
      htmlReportViewerPlaceholderBody,
    ),
    currentUserRoleProvider.overrideWithValue(UserRole.consultor),
    clientLookupProvider.overrideWithValue(_RelatoriosTestClientLookup()),
    relatorioRepositoryProvider.overrideWithValue(relatorioRepository),
    publish_repo.relatorioRepositoryProvider.overrideWithValue(
      relatorioRepository,
    ),
    if (useVisitPushRouter)
      ...relatorioRepository.storedIds.map(
        (id) => relatorioDetailProvider(id: id).overrideWith(
          (ref) async => relatorioRepository.get(id),
        ),
      ),
    occurrenceRepositoryProvider.overrideWithValue(occurrenceRepository),
    marketingCaseRepositoryProvider.overrideWithValue(
      marketingRepository ??
          FakeMarketingCaseRepository(marketingCases ?? const []),
    ),
    marketingCaseReportsLookupProvider.overrideWith(
      (ref) => MarketingCaseReportsLookupAdapter(ref),
    ),
    marketingCaseReportsListProvider.overrideWith(
      (ref) => ref.watch(marketingCaseReportsListImplProvider),
    ),
    relatorioCombinadoRepositoryProvider.overrideWithValue(
      FakeRelatorioCombinadoRepository(),
    ),
    quickPhotoListProvider.overrideWith((ref) async => const []),
    ...extraOverrides,
  ];
  if (planoOverride != null) {
    overrides.add(
      planoAtivoProvider.overrideWith((ref) async => planoOverride),
    );
  }
  if (profileOverride != null) {
    overrides.add(
      currentUserProfileProvider.overrideWith((ref) async => profileOverride),
    );
  }

  final preferences = await SharedPreferences.getInstance();
  overrides.add(
    settingsRepositoryProvider.overrideWithValue(
      SettingsRepository(preferences),
    ),
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: useVisitPushRouter
          ? MaterialApp.router(
              routerConfig: GoRouter(
                initialLocation: AppRoutes.reports,
                routes: [
                  GoRoute(
                    path: AppRoutes.reports,
                    builder: (_, __) => const RelatoriosScreen(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        builder: (_, state) => RelatorioDetailScreen(
                          relatorioId: state.pathParameters['id']!,
                        ),
                        routes: [
                          GoRoute(
                            path: 'edit',
                            builder: (_, state) => RelatorioFormScreen(
                              relatorioId: state.pathParameters['id']!,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            )
          : const MaterialApp(home: Scaffold(body: RelatoriosScreen())),
    ),
  );
  if (pumpSettle) {
    await tester.pumpAndSettle();
  } else {
    await _pumpActionFrame(tester);
  }
}

Finder _verticalScrollable() {
  return find.byWidgetPredicate(
    (widget) => widget is Scrollable && widget.axis == Axis.vertical,
  );
}

Future<void> _tapCombinar(WidgetTester tester) async {
  final scrollable = _verticalScrollable();
  // Nada vem marcado: o teste combina tudo o que está na lista.
  final markAll = find.text('Marcar todos');
  if (markAll.evaluate().isNotEmpty) {
    await tester.ensureVisible(markAll);
    await tester.tap(markAll);
    await tester.pumpAndSettle();
  }
  final target = find.ancestor(
    of: find.textContaining(RegExp(r'^Combinar \d+ em um relatório$')),
    matching: find.byType(FilledButton),
  );
  if (scrollable.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(target, 400, scrollable: scrollable.first);
  }
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _openSavedCombined(WidgetTester tester) async {
  final target = find.textContaining('salvo em');
  final scrollable = _verticalScrollable();
  if (scrollable.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(
      target.first,
      400,
      scrollable: scrollable.first,
    );
  }
  await tester.ensureVisible(target.first);
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

Future<void> _openReportCardByTitle(
  WidgetTester tester,
  String title, {
  bool fullSettle = true,
}) async {
  final target = find.byElementPredicate((element) {
    final widget = element.widget;
    if (widget is! Text || widget.data != title) return false;
    return element.findAncestorWidgetOfExactType<FilterChip>() == null;
  });
  final scrollable = _verticalScrollable();
  if (scrollable.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(
      target.first,
      500,
      scrollable: scrollable.first,
    );
  }
  await tester.ensureVisible(target.first);
  await tester.tap(target.first);
  if (fullSettle) {
    await tester.pumpAndSettle();
  } else {
    await _pumpActionFrame(tester);
  }
}

Future<void> _tapViewerToolbar(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await _pumpActionFrame(tester);
}

Future<void> _pumpActionFrame(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

class FakeOccurrenceRepository extends OccurrenceRepository {
  final Map<String, Occurrence> _store = {};

  void seed(List<Occurrence> occurrences) {
    for (final occurrence in occurrences) {
      _store[occurrence.id] = occurrence;
    }
  }

  Occurrence? get(String id) => _store[id];

  @override
  Future<Occurrence?> getById(String id) async => _store[id];

  @override
  Future<List<Occurrence>> getAllOccurrences() async {
    return _store.values
        .where((occurrence) => occurrence.syncStatus != 'deleted')
        .toList();
  }

  @override
  Future<List<Occurrence>> getOccurrencesByGroupId(String groupId) async {
    final normalized = groupId.trim();
    return _store.values.where((occurrence) {
      if (occurrence.syncStatus == 'deleted' ||
          occurrence.syncStatus == 'deleted_local') {
        return false;
      }
      return occurrence.id == normalized ||
          resolveOccurrenceGroupId(occurrence) == normalized;
    }).toList();
  }

  @override
  Future<void> updateOccurrence(Occurrence occurrence) async {
    _store[occurrence.id] = occurrence.copyWith(
      updatedAt: DateTime.now().toUtc(),
      syncStatus: 'updated',
    );
  }

  @override
  Future<void> softDeleteOccurrence(String id) async {
    final occurrence = _store[id];
    if (occurrence == null) return;
    _store[id] = occurrence.copyWith(
      updatedAt: DateTime.now().toUtc(),
      syncStatus: 'deleted',
    );
  }
}

class FakeMarketingCaseRepository implements IMarketingCaseRepository {
  final List<MarketingCase> cases;

  FakeMarketingCaseRepository(this.cases);

  @override
  Future<List<MarketingCase>> fetchMarketingCases() async => cases;

  @override
  Future<List<MarketingCase>> getLocalCases() async => cases;

  @override
  Future<void> saveToCache(List<MarketingCase> cases) async {}

  @override
  Future<void> saveSingleToCache(MarketingCase marketingCase) async {}

  @override
  Future<MarketingCase> saveCase(MarketingCase marketingCase) async {
    final index = cases.indexWhere((item) => item.id == marketingCase.id);
    if (index >= 0) {
      cases[index] = marketingCase;
    } else {
      cases.add(marketingCase);
    }
    return marketingCase;
  }

  @override
  Future<MarketingCase> saveAsDraft(MarketingCase marketingCase) async {
    final draft = MarketingCase.fromJson({
      ...marketingCase.toJson(),
      'status': 'draft',
      'sync_status': 'local_only',
    });
    final index = cases.indexWhere((item) => item.id == draft.id);
    if (index >= 0) {
      cases[index] = draft;
    } else {
      cases.add(draft);
    }
    return draft;
  }

  @override
  Future<MarketingCase> getById(String id) async {
    return cases.firstWhere((item) => item.id == id);
  }

  @override
  Future<void> updateCase(MarketingCase marketingCase) async {
    final index = cases.indexWhere((item) => item.id == marketingCase.id);
    if (index >= 0) {
      cases[index] = marketingCase;
    }
  }

  @override
  Future<MarketingCase> softDelete(String id) async {
    final index = cases.indexWhere((item) => item.id == id);
    if (index < 0) {
      throw StateError('Case não encontrado: $id');
    }
    final existing = cases[index];
    final deleted = MarketingCase.fromJson({
      ...existing.toJson(),
      'deletado_em': DateTime.utc(2026, 8, 8, 12).toIso8601String(),
      'ativo': false,
      'sync_status': 'pending_sync',
    });
    cases[index] = deleted;
    return deleted;
  }
}

class _RelatoriosTestClientLookup implements IClientLookup {
  static const _clients = <ClientSummary>[
    ClientSummary(id: 'cli-test-1', name: 'Produtor Teste', active: true),
    ClientSummary(id: 'cli-a', name: 'Produtor A', active: true),
    ClientSummary(id: 'cli-b', name: 'Produtor B', active: true),
  ];

  @override
  Future<ClientSummary?> findById(String id) async {
    for (final client in _clients) {
      if (client.id == id) return client;
    }
    return null;
  }

  @override
  Future<List<ClientSummary>> listAtivos() async => _clients;
}

MarketingCase _marketingCase({
  String id = 'mkt-1',
  String tipo = 'resultado',
  String produtorFazenda = 'Produtor Teste - Fazenda Marketing',
  String status = 'published',
  String? clientId = 'cli-test-1',
}) {
  return MarketingCase.fromJson({
    'id': id,
    'client_id': clientId,
    'tipo': tipo,
    'visibilidade': 'ouro',
    'lat': -10.1,
    'lng': -48.2,
    'localizacao_texto': 'Palmas, TO',
    'produtor_fazenda': produtorFazenda,
    'produto_utilizado': 'Produto X',
    'produtividade_valor': 72,
    'produtividade_unidade': 'sc/ha',
    'nome_vendedor': 'Vendedor Teste',
    'telefone_vendedor': '(63) 99999-0000',
    'descricao': 'Case de resultado para teste.',
    'quantidade_produzida': 1800,
    'status': status,
    'criado_em': '2026-06-04T12:00:00.000Z',
    'atualizado_em': '2026-06-04T12:00:00.000Z',
    'sync_status': 'synced',
  });
}


class _PinFieldLookup implements IFieldLookup {
  static const _field = FieldSummary(
    id: 'field-3',
    name: 'Talhão 3',
    farmId: '',
    geometry: '{"type":"Polygon","coordinates":[[[-48.40,-10.80],'
        '[-48.30,-10.80],[-48.30,-10.70],[-48.40,-10.70],[-48.40,-10.80]]]}',
  );

  @override
  Future<FieldSummary?> findById(String fieldId) async =>
      fieldId == _field.id ? _field : null;

  @override
  Future<List<FieldSummary>> listAll() async => const [_field];

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];
}

class _NoFarmLookup implements IFarmLookup {
  @override
  Future<FarmSummary?> findById(String farmId) async => null;

  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async =>
      const [];

  @override
  Future<void> saveFarm({
    required String clientId,
    required String farmId,
    required String name,
    required String city,
    required String state,
    required double areaHa,
  }) async {}
}

/// Talhão 3 dentro da Fazenda Sul, para o catálogo de lugares do produtor.
class _FarmFieldLookup implements IFieldLookup {
  static const _field = FieldSummary(
    id: 'field-3',
    name: 'Talhão 3',
    farmId: 'farm-sul',
    geometry: '{"type":"Polygon","coordinates":[[[-48.40,-10.80],'
        '[-48.30,-10.80],[-48.30,-10.70],[-48.40,-10.70],[-48.40,-10.80]]]}',
  );

  @override
  Future<FieldSummary?> findById(String fieldId) async =>
      fieldId == _field.id ? _field : null;

  @override
  Future<List<FieldSummary>> listAll() async => const [_field];

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async =>
      farmId == _field.farmId ? const [_field] : const [];
}

class _OneFarmLookup extends _NoFarmLookup {
  static const _farm = FarmSummary(
    id: 'farm-sul',
    clientId: 'cli-test-1',
    name: 'Fazenda Sul',
  );

  @override
  Future<FarmSummary?> findById(String farmId) async =>
      farmId == _farm.id ? _farm : null;

  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async =>
      const [_farm];
}
