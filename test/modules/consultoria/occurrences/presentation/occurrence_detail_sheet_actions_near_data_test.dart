import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_repository.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_detail_sheet.dart';

class _Repo extends OccurrenceRepository {
  _Repo(List<Occurrence> items) {
    for (final o in items) {
      _store[o.id] = o;
    }
  }

  final Map<String, Occurrence> _store = {};

  Occurrence? get(String id) => _store[id];

  @override
  Future<Occurrence?> getById(String id) async => _store[id];

  @override
  Future<List<Occurrence>> getAllOccurrences() async =>
      _store.values.where((o) => o.syncStatus != 'deleted').toList();

  @override
  Future<List<Occurrence>> getOccurrencesByGroupId(String groupId) async {
    // Como o repositório real: do mais novo ao mais antigo.
    return _store.values
        .where(
          (o) =>
              o.syncStatus != 'deleted' &&
              (o.id == groupId || resolveOccurrenceGroupId(o) == groupId),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<void> softDeleteOccurrence(String id) async {
    final o = _store[id];
    if (o != null) _store[id] = o.copyWith(syncStatus: 'deleted');
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  final root = Occurrence(
    id: 'root',
    type: 'Média',
    description: 'primeira',
    category: 'nutricional',
    status: 'confirmed',
    lat: -10.69,
    long: -48.38,
    createdAt: DateTime(2026, 12, 22, 13, 41),
  );
  final cont = Occurrence(
    id: 'cont',
    type: 'Média',
    description: 'continuação',
    category: 'nutricional',
    status: 'confirmed',
    groupId: 'root',
    lat: -10.69,
    long: -48.38,
    createdAt: DateTime(2026, 12, 22, 13, 50),
  );

  late _Repo repo;

  Future<void> open(WidgetTester tester, Occurrence shown) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    repo = _Repo([root, cont]);
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          occurrenceRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => OccurrenceDetailSheet.show(context, shown),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('Editar fica no card de dados, junto das informações', (
    tester,
  ) async {
    await open(tester, cont);
    expect(find.text('Dados'), findsOneWidget);
    expect(find.byKey(const ValueKey('data_card_edit')), findsOneWidget);
  });

  testWidgets('cada registro do histórico tem Editar e Excluir ao lado', (
    tester,
  ) async {
    await open(tester, cont);
    expect(find.byKey(const ValueKey('history_item_edit')), findsNWidgets(2));
    expect(find.byKey(const ValueKey('history_item_delete')), findsNWidgets(2));
    expect(find.text('Aberta agora'), findsOneWidget);
  });

  testWidgets('excluir outro registro pede confirmação e mantém a ficha', (
    tester,
  ) async {
    await open(tester, cont);
    // Itens vêm do mais novo ao mais antigo: o último é o registro raiz.
    await tester.tap(find.byKey(const ValueKey('history_item_delete')).last);
    await tester.pumpAndSettle();

    expect(find.text('Excluir Nutrientes?'), findsOneWidget);
    expect(find.textContaining('Registro de 22/12/2026 13:41'), findsOneWidget);
    expect(
      find.textContaining('O outro registro do pin continua'),
      findsOneWidget,
    );
    expect(repo.get('root')!.syncStatus, isNot('deleted'));

    await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
    await tester.pumpAndSettle();

    expect(repo.get('root')!.syncStatus, 'deleted');
    expect(repo.get('cont')!.syncStatus, isNot('deleted'));
    // A ficha aberta (continuação) segue na tela.
    expect(find.text('Dados'), findsOneWidget);
  });

  testWidgets('cancelar a confirmação não exclui nada', (tester) async {
    await open(tester, cont);
    await tester.tap(find.byKey(const ValueKey('history_item_delete')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(repo.get('root')!.syncStatus, isNot('deleted'));
    expect(repo.get('cont')!.syncStatus, isNot('deleted'));
  });
}
