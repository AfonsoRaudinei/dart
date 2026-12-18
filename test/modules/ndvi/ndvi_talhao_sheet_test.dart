import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_color_class.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/ndvi/presentation/providers/ndvi_display_mode_provider.dart';
import 'package:soloforte_app/modules/ndvi/presentation/providers/ndvi_providers.dart';
import 'package:soloforte_app/modules/ndvi/presentation/widgets/ndvi_talhao_sheet.dart';

void main() {
  const fieldId = 'F1';
  const fieldName = 'Talhão Teste';

  testWidgets('Estado loading — CircularProgressIndicator visível', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ndviImagesProvider(fieldId).overrideWith((ref) {
            return Future.delayed(
              const Duration(seconds: 1),
              () => <NdviImage>[],
            );
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: NdviTalhaoSheet(fieldId: fieldId, fieldName: fieldName),
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Resolve pending timer to avoid test failure
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Estado empty — texto "Nenhuma imagem" visível', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ndviImagesProvider(fieldId).overrideWith((ref) => <NdviImage>[]),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: NdviTalhaoSheet(fieldId: fieldId, fieldName: fieldName),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(
      find.text('Nenhuma imagem disponível para este talhão'),
      findsOneWidget,
    );
  });

  testWidgets('Estado com 1 imagem — ambas as setas desabilitadas', (
    tester,
  ) async {
    final images = [
      NdviImage(
        id: '1',
        fieldId: fieldId,
        imageDate: DateTime(2026, 1, 1),
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'auto',
        fetchedAt: DateTime.now(),
        syncStatus: 0,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [ndviImagesProvider(fieldId).overrideWith((ref) => images)],
        child: const MaterialApp(
          home: Scaffold(
            body: NdviTalhaoSheet(fieldId: fieldId, fieldName: fieldName),
          ),
        ),
      ),
    );

    await tester.pump();

    final leftArrow = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_left_rounded),
    );
    final rightArrow = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
    );

    expect(leftArrow.onPressed, isNull);
    expect(rightArrow.onPressed, isNull);
  });

  testWidgets(
    'Controle de visualizacao inicia colorido, alterna para mascara e volta',
    (tester) async {
      final images = [
        NdviImage(
          id: '1',
          fieldId: fieldId,
          imageDate: DateTime(2026, 1, 1),
          ndviMin: 0.1,
          ndviMax: 0.8,
          ndviMean: 0.5,
          source: 'auto',
          fetchedAt: DateTime.now(),
          syncStatus: 0,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ndviImagesProvider(fieldId).overrideWith((ref) => images),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: NdviTalhaoSheet(fieldId: fieldId, fieldName: fieldName),
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('NDVI'), findsOneWidget);
      expect(find.text('Máscara verde'), findsOneWidget);
      expect(find.text('Modo: NDVI'), findsOneWidget);
      expect(find.text('01/01/2026'), findsOneWidget);
      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('Indisponivel'), findsOneWidget);
      for (final item in NdviColorClass.values) {
        expect(find.text('${item.label} (${item.range})'), findsOneWidget);
      }

      var control = tester.widget<SegmentedButton<NdviDisplayMode>>(
        find.byType(SegmentedButton<NdviDisplayMode>),
      );
      expect(control.selected, {NdviDisplayMode.color});

      await tester.tap(find.text('Máscara verde'));
      await tester.pump();

      control = tester.widget<SegmentedButton<NdviDisplayMode>>(
        find.byType(SegmentedButton<NdviDisplayMode>),
      );
      expect(control.selected, {NdviDisplayMode.greenMask});
      expect(find.text('Modo: Mascara verde'), findsOneWidget);
      expect(find.text('Vegetacao'), findsOneWidget);
      expect(find.text('Nao vegetacao'), findsOneWidget);

      await tester.tap(find.text('NDVI'));
      await tester.pump();

      control = tester.widget<SegmentedButton<NdviDisplayMode>>(
        find.byType(SegmentedButton<NdviDisplayMode>),
      );
      expect(control.selected, {NdviDisplayMode.color});
    },
  );

  testWidgets('Estado com 3 imagens — navegação correta', (tester) async {
    final images = [
      NdviImage(
        id: '3',
        fieldId: fieldId,
        imageDate: DateTime(2026, 3, 1),
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.7,
        source: 'auto',
        fetchedAt: DateTime.now(),
        syncStatus: 0,
      ),
      NdviImage(
        id: '2',
        fieldId: fieldId,
        imageDate: DateTime(2026, 2, 1),
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.6,
        source: 'auto',
        fetchedAt: DateTime.now(),
        syncStatus: 0,
      ),
      NdviImage(
        id: '1',
        fieldId: fieldId,
        imageDate: DateTime(2026, 1, 1),
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'auto',
        fetchedAt: DateTime.now(),
        syncStatus: 0,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [ndviImagesProvider(fieldId).overrideWith((ref) => images)],
        child: const MaterialApp(
          home: Scaffold(
            body: NdviTalhaoSheet(fieldId: fieldId, fieldName: fieldName),
          ),
        ),
      ),
    );

    await tester.pump();

    // Index 0 (mais recente)
    expect(find.text('1 de 3 imagens'), findsOneWidget);

    final rightArrow = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
    );
    expect(rightArrow.onPressed, isNull); // Não tem mais recente

    final leftArrow = find.widgetWithIcon(
      IconButton,
      Icons.chevron_left_rounded,
    );
    await tester.tap(leftArrow);
    await tester.pump();

    expect(find.text('2 de 3 imagens'), findsOneWidget);
  });

  testWidgets('Chips de data permitem trocar a imagem atual', (tester) async {
    final today = DateTime.now();
    final newerScene = DateTime(
      today.year,
      today.month,
      today.day,
    ).subtract(const Duration(days: 2));
    final olderScene = DateTime(
      today.year,
      today.month,
      today.day,
    ).subtract(const Duration(days: 4));
    final chipNewer = ndviDateChipLabel(newerScene);
    final chipOlder = ndviDateChipLabel(olderScene);
    final datePillOlder =
        '${olderScene.day.toString().padLeft(2, '0')}/'
        '${olderScene.month.toString().padLeft(2, '0')}/'
        '${olderScene.year}';

    final images = [
      NdviImage(
        id: '3',
        fieldId: fieldId,
        imageDate: newerScene,
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.7,
        source: 'sentinel',
        fetchedAt: DateTime.now(),
        syncStatus: 0,
      ),
      NdviImage(
        id: '2',
        fieldId: fieldId,
        imageDate: olderScene,
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.6,
        source: 'planet_preview',
        fetchedAt: DateTime.now(),
        syncStatus: 0,
        imageUrl: 'https://example.com/test.png',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [ndviImagesProvider(fieldId).overrideWith((ref) => images)],
        child: const MaterialApp(
          home: Scaffold(
            body: NdviTalhaoSheet(fieldId: fieldId, fieldName: fieldName),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.text(chipNewer), findsOneWidget);
    expect(find.text(chipOlder), findsOneWidget);
    expect(find.text('Sentinel NDVI'), findsOneWidget);

    await tester.tap(find.text(chipOlder));
    await tester.pump();

    expect(find.text('Preview RGB (Planet)'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text(datePillOlder), findsOneWidget);
  });

  group('data sem imagem no aparelho', () {
    final stub = NdviImage(
      id: 'F1_2026-12-10',
      fieldId: fieldId,
      imageDate: DateTime(2026, 12, 10),
      ndviMin: 0,
      ndviMax: 0,
      ndviMean: 0,
      source: 'sentinel',
      fetchedAt: DateTime(2026, 12, 11),
      syncStatus: 0,
    );

    Future<void> pumpSheet(
      WidgetTester tester,
      Future<NdviImage?> Function() ensure, {
      Set<String> stale = const {},
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ndviImagesProvider(fieldId).overrideWith((ref) => [stub]),
            ndviEnsureCurrentDateProvider(
              fieldId,
            ).overrideWith((ref) => ensure()),
            ndviStaleFieldsProvider.overrideWith((ref) => stale),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: NdviTalhaoSheet(fieldId: fieldId, fieldName: fieldName),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('mostra que está baixando', (tester) async {
      await pumpSheet(tester, () => Completer<NdviImage?>().future);
      expect(find.text('Baixando a imagem desta data…'), findsOneWidget);
      expect(find.byKey(const Key('ndvi_date_retry')), findsNothing);
    });

    testWidgets('erro de rede mostra aviso e tenta só esta data', (
      tester,
    ) async {
      var calls = 0;
      await pumpSheet(tester, () async {
        calls++;
        throw Exception('sem rede');
      });
      expect(find.byKey(const Key('ndvi_date_error')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('ndvi_date_retry')));
      await tester.pump();
      await tester.pump();
      expect(calls, 2);
    });

    testWidgets('falha do satélite mostra o motivo', (tester) async {
      await pumpSheet(
        tester,
        () async => NdviImage(
          id: 'F1_2026-12-10',
          fieldId: fieldId,
          imageDate: DateTime(2026, 12, 10),
          ndviMin: 0,
          ndviMax: 0,
          ndviMean: 0,
          source: 'unavailable',
          fetchedAt: DateTime(2026, 12, 11),
          syncStatus: 0,
          sentinelDegradedReason: 'cdse_process_failed',
        ),
        stale: {fieldId},
      );
      expect(find.text('Processamento NDVI falhou nesta data.'), findsOneWidget);
      expect(find.byKey(const Key('ndvi_stale_notice')), findsOneWidget);
    });
  });
}
