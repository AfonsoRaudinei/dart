import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_active_visit_context_lookup.dart';
import 'package:soloforte_app/core/contracts/i_active_visit_context_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/models/occurrence_form_draft.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/models/occurrence_talhao_prefill.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/providers/occurrence_draft_provider.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_client_selector.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_creation_sheet.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';

class _FakeClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async => null;

  @override
  Future<List<ClientSummary>> listAtivos() async => const [];
}

class _TwoClientLookup implements IClientLookup {
  _TwoClientLookup({this.delay});

  final Future<void>? delay;

  static const clients = [
    ClientSummary(id: 'client-a', name: 'Cliente A', active: true),
    ClientSummary(id: 'client-b', name: 'Cliente B', active: true),
  ];

  @override
  Future<ClientSummary?> findById(String id) async {
    if (delay != null) await delay;
    return clients.where((client) => client.id == id).firstOrNull;
  }

  @override
  Future<List<ClientSummary>> listAtivos() async {
    if (delay != null) await delay;
    return clients;
  }
}

class _EmptyVisitLookup implements IActiveVisitContextLookup {
  @override
  Future<ActiveVisitContext?> getActiveContext() async => null;
}

void main() {
  const lat = -10.12345;
  const lng = -48.54321;

  group('OccurrenceCreationSheet draft restore', () {
    testWidgets('restaura descrição do rascunho keyed por pin', (tester) async {
      final pinKey = OccurrenceFormDraft.pinKeyFor(lat, lng);
      final container = ProviderContainer(
        overrides: [
          currentUserRoleProvider.overrideWithValue(UserRole.consultor),
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          activeVisitContextLookupProvider.overrideWithValue(_EmptyVisitLookup()),
        ],
      );
      addTearDown(container.dispose);

      container.read(occurrenceDraftProvider(pinKey).notifier).state =
          const OccurrenceFormDraft(
        description: 'Ferrugem detectada no talhão norte',
        selectedCategoryValue: 'doenca',
        urgency: 'Alta',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: OccurrenceCreationSheet(
                latitude: lat,
                longitude: lng,
                onConfirm: _noopConfirm,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Asserção na ordem do ListView: urgência aparece antes da descrição e
      // sai da viewport (deixando de existir na árvore) ao rolar adiante.
      final urgencia = find.byKey(const Key('occurrence_urgency_slider'));
      await _scrollUntilVisible(tester, urgencia);
      expect(urgencia, findsOneWidget);

      await _scrollUntilVisible(
        tester,
        find.text('Ferrugem detectada no talhão norte'),
      );
      expect(find.text('Ferrugem detectada no talhão norte'), findsOneWidget);
    });

    testWidgets('persiste rascunho no dispose e restaura no remount', (
      tester,
    ) async {
      final pinKey = OccurrenceFormDraft.pinKeyFor(lat, lng);
      final container = ProviderContainer(
        overrides: [
          currentUserRoleProvider.overrideWithValue(UserRole.consultor),
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          activeVisitContextLookupProvider.overrideWithValue(_EmptyVisitLookup()),
        ],
      );
      addTearDown(container.dispose);

      Widget buildSheet() {
        return UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: OccurrenceCreationSheet(
                latitude: lat,
                longitude: lng,
                onConfirm: _noopConfirm,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildSheet());
      await tester.pumpAndSettle();

      final descField = find.widgetWithText(
        TextField,
        'Descreva a ocorrência…',
      );
      await _scrollUntilVisible(tester, descField);

      await tester.enterText(descField, 'Dados antes da câmera');
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final saved = container.read(occurrenceDraftProvider(pinKey));
      expect(saved, isNotNull);
      expect(saved!.description, 'Dados antes da câmera');

      await tester.pumpWidget(buildSheet());
      await tester.pumpAndSettle();

      await _scrollUntilVisible(tester, find.text('Dados antes da câmera'));

      expect(find.text('Dados antes da câmera'), findsOneWidget);
    });

    testWidgets('rascunho com cliente B vence o prefill do talhão A', (
      tester,
    ) async {
      final pinKey = OccurrenceFormDraft.pinKeyFor(lat, lng);
      final container = ProviderContainer(
        overrides: [
          currentUserRoleProvider.overrideWithValue(UserRole.consultor),
          clientLookupProvider.overrideWithValue(_TwoClientLookup()),
          activeVisitContextLookupProvider.overrideWithValue(
            _EmptyVisitLookup(),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(occurrenceDraftProvider(pinKey).notifier).state =
          const OccurrenceFormDraft(
            clientId: 'client-b',
            description: 'Rascunho com outro cliente',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: OccurrenceCreationSheet(
                latitude: lat,
                longitude: lng,
                talhaoPrefill: OccurrenceTalhaoPrefill(
                  fieldId: 'field-1',
                  talhaoNome: 'Talhão 1',
                  clientId: 'client-a',
                ),
                onConfirm: _noopConfirm,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selector = tester.widget<OccurrenceClientSelector>(
        find.byType(OccurrenceClientSelector),
      );
      expect(selector.selectedClient?.id, 'client-b');
    });

    testWidgets('salvar antes da lista carregar usa o cliente do rascunho', (
      tester,
    ) async {
      final pinKey = OccurrenceFormDraft.pinKeyFor(lat, lng);
      final delay = Completer<void>();
      OccurrenceFormData? submitted;
      final container = ProviderContainer(
        overrides: [
          currentUserRoleProvider.overrideWithValue(UserRole.consultor),
          clientLookupProvider.overrideWithValue(
            _TwoClientLookup(delay: delay.future),
          ),
          activeVisitContextLookupProvider.overrideWithValue(
            _EmptyVisitLookup(),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(occurrenceDraftProvider(pinKey).notifier).state =
          const OccurrenceFormDraft(
            clientId: 'client-b',
            description: 'Lagarta no talhão',
            selectedCategoryValue: 'praga',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: OccurrenceCreationSheet(
                latitude: lat,
                longitude: lng,
                talhaoPrefill: const OccurrenceTalhaoPrefill(
                  fieldId: 'field-1',
                  talhaoNome: 'Talhão 1',
                  clientId: 'client-a',
                ),
                onConfirm: (data) async {
                  submitted = data;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.scrollUntilVisible(
        find.text('Salvar'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Salvar'));
      await tester.pump();

      expect(submitted?.clientId, 'client-b');
      delay.complete();
      await tester.pumpAndSettle();
    });
  });
}

Future<void> _noopConfirm(_) async {}

/// O formulário é um [ListView]: campos fora da viewport não existem na árvore.
Future<void> _scrollUntilVisible(WidgetTester tester, Finder target) async {
  await tester.dragUntilVisible(
    target,
    find.byType(ListView).first,
    const Offset(0, -150),
  );
  await tester.pumpAndSettle();
}
