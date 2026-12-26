import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/html_templates/html_report_viewer.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_repository.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/occurrence_detail_report_actions.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_creation_sheet.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_detail_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets(
    'detalhe no mapa omite status Rascunho/Confirmada e exibe ações de relatório',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferencesService = PreferencesService(
        await SharedPreferences.getInstance(),
      );
      final occurrence = Occurrence(
        id: 'occ-report-actions',
        type: 'Média',
        description: 'Praga leve no talhão',
        status: 'draft',
        createdAt: DateTime.utc(2026, 10, 1, 14, 0),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(preferencesService),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => OccurrenceDetailSheet.show(
                  context,
                  occurrence,
                ),
                child: const Text('abrir-detalhe'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('abrir-detalhe'));
      await tester.pumpAndSettle();

      expect(find.text('Status'), findsNothing);
      expect(find.text('Rascunho'), findsNothing);
      expect(find.text('Confirmada'), findsNothing);
      expect(find.text('Abrir relatório'), findsOneWidget);
      expect(find.text('Exportar HTML'), findsOneWidget);
      expect(find.textContaining('Urgência'), findsOneWidget);
    },
  );

  Future<void> pumpDetail(
    WidgetTester tester,
    Occurrence occurrence, {
    Future<void> Function(BuildContext, Occurrence)? onExportLocation,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final preferencesService = PreferencesService(
      await SharedPreferences.getInstance(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(preferencesService),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => OccurrenceDetailSheet.show(
                context,
                occurrence,
                onExportLocation: onExportLocation,
              ),
              child: const Text('abrir-detalhe'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('abrir-detalhe'));
    await tester.pumpAndSettle();
  }

  Occurrence buildOccurrence(String category) => Occurrence(
        id: 'occ-$category',
        type: 'Média',
        description: 'sede',
        status: 'draft',
        category: category,
        lat: -10.18,
        long: -48.88,
        createdAt: DateTime.utc(2026, 9, 21, 16, 19),
      );

  testWidgets(
    'área visitada com callback exibe Exportar localização e oculta urgência',
    (tester) async {
      Occurrence? exported;
      await pumpDetail(
        tester,
        buildOccurrence(kOccurrenceAreaVisitadaCategory),
        onExportLocation: (_, o) async => exported = o,
      );

      expect(find.text('Exportar localização'), findsOneWidget);
      expect(find.textContaining('Urgência'), findsNothing);

      await tester.ensureVisible(find.text('Exportar localização'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exportar localização'));
      await tester.pumpAndSettle();
      expect(exported?.id, 'occ-$kOccurrenceAreaVisitadaCategory');
    },
  );

  testWidgets('área visitada sem callback não exibe Exportar localização', (
    tester,
  ) async {
    await pumpDetail(tester, buildOccurrence(kOccurrenceAreaVisitadaCategory));

    expect(find.text('Exportar localização'), findsNothing);
  });

  testWidgets('outras categorias não exibem Exportar localização', (
    tester,
  ) async {
    await pumpDetail(
      tester,
      buildOccurrence('insetos'),
      onExportLocation: (context, occurrence) async {},
    );

    expect(find.text('Exportar localização'), findsNothing);
    expect(find.textContaining('Urgência'), findsOneWidget);
  });

  group('autor x não autor', () {
    setUp(() {
      LocalSessionIdentity.resetForTesting();
      LocalSessionIdentity.remember('eu');
    });
    tearDown(LocalSessionIdentity.resetForTesting);

    Occurrence owned({required String owner, String? cachedByUserId}) =>
        Occurrence(
          id: 'occ-owner',
          type: 'Média',
          description: 'compartilhada',
          status: 'draft',
          category: 'insetos',
          lat: -10.18,
          long: -48.88,
          ownerUserId: owner,
          cachedByUserId: cachedByUserId,
          createdAt: DateTime.utc(2026, 10, 2),
        );

    HtmlReportViewerActions actionsFor(Occurrence occurrence) {
      final container = ProviderContainer(
        overrides: [
          occurrenceRepositoryProvider.overrideWithValue(
            FakeOccurrenceRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);
      return occurrenceReportHtmlViewerActions(container, occurrence);
    }

    final others = {
      'outro autor': owned(owner: 'outro'),
      'cópia do vínculo': owned(owner: 'outro', cachedByUserId: 'eu'),
    };

    for (final entry in others.entries) {
      testWidgets('${entry.key}: abre e envia, sem editar', (tester) async {
        await pumpDetail(tester, entry.value);

        expect(find.text('Abrir relatório'), findsOneWidget);
        expect(find.text('Exportar HTML'), findsOneWidget);
        expect(find.text('Editar'), findsNothing);
        expect(find.text('Excluir ocorrência'), findsNothing);
        expect(
          OccurrenceDetailSheet.occurrencePinCorrectionEligible(entry.value),
          isFalse,
        );

        final actions = actionsFor(entry.value);
        expect(actions.onEdit, isNull);
        expect(actions.onConfirm, isNull);
        expect(actions.onDelete, isNull);
        expect(actions.onViewLocation, isNotNull);
      });
    }

    testWidgets('autor: abre, envia e edita', (tester) async {
      final mine = owned(owner: 'eu');
      await pumpDetail(tester, mine);

      expect(find.text('Abrir relatório'), findsOneWidget);
      expect(find.text('Exportar HTML'), findsOneWidget);
      // Editar no cabeçalho e no card de dados.
      expect(find.text('Editar'), findsNWidgets(2));
      await tester.scrollUntilVisible(find.text('Excluir ocorrência'), 200);
      expect(find.text('Excluir ocorrência'), findsOneWidget);
      expect(OccurrenceDetailSheet.occurrencePinCorrectionEligible(mine), isTrue);

      final actions = actionsFor(mine);
      expect(actions.onEdit, isNotNull);
      expect(actions.onConfirm, isNotNull);
      expect(actions.onDelete, isNotNull);
    });
  });

  group('HtmlReportViewer ações com sheet pai', () {
    Future<void> pumpHarness(
      WidgetTester tester,
      FakeOccurrenceRepository repository,
      Occurrence occurrence,
      _PopRecorder popRecorder,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            occurrenceRepositoryProvider.overrideWithValue(repository),
            htmlReportViewerBodyBuilderProvider.overrideWithValue(
              (_) => const SizedBox(key: Key('fake-html-body')),
            ),
          ],
          child: MaterialApp(
            navigatorObservers: [popRecorder],
            home: _OccurrenceReportViewerHarness(occurrence: occurrence),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open-parent-sheet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open-viewer'));
      await tester.pumpAndSettle();
      expect(find.byType(HtmlReportViewer), findsOneWidget);
    }

    testWidgets('confirmar não faz pop síncrono do pai com viewer aberto', (
      tester,
    ) async {
      final popRecorder = _PopRecorder();
      final occurrence = Occurrence(
        id: 'occ-confirm-stack',
        type: 'Média',
        description: 'Confirmar stack',
        status: 'draft',
        createdAt: DateTime.utc(2026, 10, 2),
      );
      final repository = FakeOccurrenceRepository()..seed([occurrence]);

      await pumpHarness(tester, repository, occurrence, popRecorder);

      final viewerContext = tester.element(find.byType(HtmlReportViewer));
      final actions = tester
          .widget<HtmlReportViewer>(find.byType(HtmlReportViewer))
          .actions!;
      final done = await actions.onConfirm!(viewerContext);
      expect(done, isTrue);
      expect(repository.get('occ-confirm-stack')?.status, 'confirmed');
      expect(popRecorder.popCount, 0);
      expect(find.byType(HtmlReportViewer), findsOneWidget);
    });

    testWidgets('ocorrência excluída no confirm não grava', (tester) async {
      final snapshot = Occurrence(
        id: 'occ-confirm-tombstone',
        type: 'Média',
        description: 'Snapshot do viewer',
        status: 'draft',
        createdAt: DateTime.utc(2026, 10, 2),
      );
      final repository = FakeOccurrenceRepository()
        ..seed([
          snapshot.copyWith(
            syncStatus: 'deleted_local',
            deletedAt: '2026-11-06T12:00:00Z',
          ),
        ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            occurrenceRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(home: Scaffold(body: Text('viewer-host'))),
        ),
      );

      final viewerContext = tester.element(find.text('viewer-host'));
      final actions = occurrenceReportHtmlViewerActions(
        ProviderScope.containerOf(viewerContext),
        snapshot,
      );
      final done = await actions.onConfirm!(viewerContext);
      await tester.pump();

      expect(done, isFalse);
      expect(repository.updateCount, 0);
      expect(repository.get('occ-confirm-tombstone')?.status, 'draft');
      expect(find.text(kOccurrenceDeletedMessage), findsOneWidget);
      expect(find.text('viewer-host'), findsOneWidget);
    });

    testWidgets('excluir não faz pop síncrono do pai com viewer aberto', (
      tester,
    ) async {
      final popRecorder = _PopRecorder();
      final occurrence = Occurrence(
        id: 'occ-delete-stack',
        type: 'Média',
        description: 'Excluir stack',
        status: 'draft',
        createdAt: DateTime.utc(2026, 10, 2),
      );
      final repository = FakeOccurrenceRepository()..seed([occurrence]);

      await pumpHarness(tester, repository, occurrence, popRecorder);

      final viewerContext = tester.element(find.byType(HtmlReportViewer));
      final actions = tester
          .widget<HtmlReportViewer>(find.byType(HtmlReportViewer))
          .actions!;
      final done = await actions.onDelete!(viewerContext);
      expect(done, isTrue);
      expect(repository.get('occ-delete-stack')?.syncStatus, 'deleted');
      expect(popRecorder.popCount, 0);
      expect(find.byType(HtmlReportViewer), findsOneWidget);
    });
  });

  group('Editar no relatório com vários registros', () {
    setUp(() {
      LocalSessionIdentity.resetForTesting();
      LocalSessionIdentity.remember('eu');
    });
    tearDown(LocalSessionIdentity.resetForTesting);

    Occurrence registro(
      String id,
      String category,
      DateTime createdAt, {
      String owner = 'eu',
    }) => Occurrence(
      id: id,
      type: 'Média',
      description: '',
      status: 'draft',
      category: category,
      lat: -10.18,
      long: -48.88,
      ownerUserId: owner,
      createdAt: createdAt,
    );

    final nodulos = registro('occ-nodulos', 'nodulos', DateTime(2026, 12, 16));
    final ervas = registro('occ-ervas', 'daninhas', DateTime(2026, 12, 25));

    test('mantém o número do relatório e pula o que não é seu', () {
      final alheio = registro(
        'occ-alheio',
        'insetos',
        DateTime(2026, 12, 20),
        owner: 'outro',
      );

      final steps = occurrenceReportEditableSteps([
        nodulos,
        alheio,
        ervas,
      ], 'eu');

      expect(steps.map((s) => s.occurrence.id), ['occ-nodulos', 'occ-ervas']);
      expect(steps.map((s) => s.index), [0, 2]);
      expect(steps.map(occurrenceReportEditStepLabel), [
        'Registro 1 · 16/12/2026 · Nódulos',
        'Registro 3 · 25/12/2026 · Ervas Daninhas',
      ]);
    });

    testWidgets('pergunta o registro e abre a edição do escolhido', (
      tester,
    ) async {
      final repository = FakeOccurrenceRepository()..seed([nodulos, ervas]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            occurrenceRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => HtmlReportViewer(
                      title: 'Ocorrência',
                      htmlContent: '<html></html>',
                      bodyBuilder: (_) => const SizedBox(),
                      actions: occurrenceReportHtmlViewerActions(
                        ProviderScope.containerOf(context, listen: false),
                        ervas,
                        registros: [nodulos, ervas],
                      ),
                    ),
                  ),
                ),
                child: const Text('abrir-relatorio'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir-relatorio'));
      await tester.pumpAndSettle();

      final viewerContext = tester.element(find.byType(HtmlReportViewer));
      final actions = tester
          .widget<HtmlReportViewer>(find.byType(HtmlReportViewer))
          .actions!;
      unawaited(actions.onEdit!(viewerContext));
      await tester.pumpAndSettle();

      expect(find.text('Qual registro você quer editar?'), findsOneWidget);
      expect(find.text('Registro 1 · 16/12/2026 · Nódulos'), findsOneWidget);
      expect(
        find.text('Registro 2 · 25/12/2026 · Ervas Daninhas'),
        findsOneWidget,
      );

      await tester.tap(find.text('Registro 1 · 16/12/2026 · Nódulos'));
      await tester.pumpAndSettle();

      final sheet = tester.widget<OccurrenceCreationSheet>(
        find.byType(OccurrenceCreationSheet),
      );
      expect(sheet.initialOccurrence?.id, 'occ-nodulos');
      expect(find.byType(HtmlReportViewer), findsNothing);
    });

    testWidgets('fechar a pergunta mantém o relatório aberto', (tester) async {
      final repository = FakeOccurrenceRepository()..seed([nodulos, ervas]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            occurrenceRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => HtmlReportViewer(
                title: 'Ocorrência',
                htmlContent: '<html></html>',
                bodyBuilder: (_) => const SizedBox(),
                actions: occurrenceReportHtmlViewerActions(
                  ProviderScope.containerOf(context, listen: false),
                  ervas,
                  registros: [nodulos, ervas],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final viewerContext = tester.element(find.byType(HtmlReportViewer));
      final actions = tester
          .widget<HtmlReportViewer>(find.byType(HtmlReportViewer))
          .actions!;
      final edit = actions.onEdit!(viewerContext);
      await tester.pumpAndSettle();
      expect(find.text('Qual registro você quer editar?'), findsOneWidget);

      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      await edit;

      expect(find.text('Qual registro você quer editar?'), findsNothing);
      expect(find.byType(OccurrenceCreationSheet), findsNothing);
      expect(find.byType(HtmlReportViewer), findsOneWidget);
    });
  });
}

class _PopRecorder extends NavigatorObserver {
  int popCount = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popCount++;
    super.didPop(route, previousRoute);
  }
}

class _OccurrenceReportViewerHarness extends ConsumerWidget {
  const _OccurrenceReportViewerHarness({required this.occurrence});

  final Occurrence occurrence;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (sheetContext) {
                  return Scaffold(
                    body: Column(
                      children: [
                        const Text('parent-occurrence-sheet'),
                        TextButton(
                          onPressed: () async {
                            final container = ProviderScope.containerOf(
                              sheetContext,
                              listen: false,
                            );
                            await Navigator.of(sheetContext).push(
                              MaterialPageRoute<void>(
                                builder: (_) => HtmlReportViewer(
                                  title: 'Test',
                                  htmlContent: '<html></html>',
                                  bodyBuilder: (_) =>
                                      const SizedBox(key: Key('fake-body')),
                                  actions: occurrenceReportHtmlViewerActions(
                                    container,
                                    occurrence,
                                    closeParentSheetOnAction: true,
                                    parentSheetContext: sheetContext,
                                  ),
                                ),
                              ),
                            );
                          },
                          child: const Text('open-viewer'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
          child: const Text('open-parent-sheet'),
        ),
      ),
    );
  }
}

class FakeOccurrenceRepository extends OccurrenceRepository {
  final Map<String, Occurrence> _store = {};

  void seed(List<Occurrence> occurrences) {
    for (final occurrence in occurrences) {
      _store[occurrence.id] = occurrence;
    }
  }

  Occurrence? get(String id) => _store[id];

  int updateCount = 0;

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
    updateCount++;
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
