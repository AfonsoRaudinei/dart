import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_active_visit_context_lookup.dart';
import 'package:soloforte_app/core/contracts/i_active_visit_context_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup_provider.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/models/occurrence_talhao_prefill.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_creation_sheet.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';

class _FakeClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async => null;

  @override
  Future<List<ClientSummary>> listAtivos() async => const [];
}

class _EmptyVisitLookup implements IActiveVisitContextLookup {
  @override
  Future<ActiveVisitContext?> getActiveContext() async => null;
}

class _FakeFieldLookup implements IFieldLookup {
  @override
  Future<FieldSummary?> findById(String fieldId) async => null;

  @override
  Future<List<FieldSummary>> listAll() async => const [];

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];
}

class _FakeFarmLookup implements IFarmLookup {
  @override
  Future<FarmSummary?> findById(String farmId) async => null;

  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async => const [];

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

Future<void> _pumpNewPlantio(
  WidgetTester tester, {
  required OccurrenceConfirmCallback onConfirm,
  Occurrence? initialOccurrence,
}) async {
  tester.view.physicalSize = const Size(430, 3600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserRoleProvider.overrideWithValue(UserRole.consultor),
        clientLookupProvider.overrideWithValue(_FakeClientLookup()),
        activeVisitContextLookupProvider.overrideWithValue(_EmptyVisitLookup()),
        iFieldLookupProvider.overrideWithValue(_FakeFieldLookup()),
        iFarmLookupProvider.overrideWithValue(_FakeFarmLookup()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: OccurrenceCreationSheet(
            latitude: -10.72,
            longitude: -48.38,
            initialCategoryValue: 'plantio',
            initialOccurrence: initialOccurrence,
            talhaoPrefill: initialOccurrence == null
                ? const OccurrenceTalhaoPrefill(
                    fieldId: 'field-1',
                    talhaoNome: 'Talhão 1',
                    clientId: 'client-1',
                  )
                : null,
            onConfirm: onConfirm,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('atalho Acompanhar emergência foca a fase sem sanfona', (
    tester,
  ) async {
    await _pumpNewPlantio(tester, onConfirm: (_) async {});

    expect(find.text('Acompanhar emergência'), findsOneWidget);
    expect(find.text('Execução'), findsOneWidget);
    expect(find.text('Emergência'), findsOneWidget);
    expect(find.byType(ExpansionTile), findsNothing);
    expect(
      find.byKey(const Key('occurrence_plantio_inicio_field')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const Key('occurrence_plantio_emergencia_shortcut')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('occurrence_plantio_emergencia_field')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('occurrence_plantio_inicio_field')),
      findsOneWidget,
    );
  });

  testWidgets('só emergência salva sem início de plantio', (tester) async {
    OccurrenceFormData? submitted;
    await _pumpNewPlantio(tester, onConfirm: (data) async => submitted = data);

    await tester.tap(
      find.byKey(const Key('occurrence_plantio_emergencia_shortcut')),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('occurrence_plantio_emergencia_field')),
    );
    await tester.tap(find.text('Boa'));
    await tester.pump();

    await tester.tap(find.text('Salvar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(submitted, isNotNull);
    expect(submitted!.category, 'plantio');
    expect(submitted!.dataPlantio, isNull);
    expect(submitted!.dataEmergencia, isNotNull);
    expect(submitted!.avaliacaoEmergencia, 'boa');
  });

  testWidgets('ciclo não repete a legenda e o DAP fica no cartão do início', (
    tester,
  ) async {
    await _pumpNewPlantio(
      tester,
      onConfirm: (_) async {},
      initialOccurrence: Occurrence(
        id: 'plantio-1',
        type: 'media',
        description: '',
        createdAt: DateTime(2020, 1, 15),
        category: 'plantio',
        dataPlantio: '2020-01-15',
        cicloDias: 115,
      ),
    );

    expect(find.text('115 dias'), findsNothing);
    expect(find.text('Estande (planejado)'), findsOneWidget);
    expect(find.text('Estande observado'), findsNothing);
    expect(find.byType(ExpansionTile), findsNothing);

    final inicio = find.byKey(const Key('occurrence_plantio_inicio_field'));
    final card = find.descendant(
      of: inicio,
      matching: find.byType(InputDecorator),
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('dias após o plantio (DAP)'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('occurrence_plantio_termino_field')),
        matching: find.textContaining('dias após o plantio (DAP)'),
      ),
      findsNothing,
    );
  });
}
