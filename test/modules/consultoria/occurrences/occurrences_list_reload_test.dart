import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_access_reader.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_access_reader_provider.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_repository.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';

/// A primeira consulta responde; as seguintes ficam presas (sinal fraco).
class _SlowAccessReader implements IOccurrenceAccessReader {
  int calls = 0;

  @override
  Future<Set<String>> loadActiveClientIds() {
    calls++;
    if (calls == 1) return Future.value(const <String>{});
    return Completer<Set<String>>().future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRepository extends OccurrenceRepository {
  double lat = -10.0;

  @override
  Future<List<Occurrence>> getAllOccurrences() async => [
    Occurrence(
      id: 'o1',
      type: 'Info',
      description: '',
      lat: lat,
      long: -49.0,
      createdAt: DateTime(2026),
    ),
  ];
}

void main() {
  late _SlowAccessReader reader;
  late _FakeRepository repository;
  late ProviderContainer container;

  setUp(() {
    reader = _SlowAccessReader();
    repository = _FakeRepository();
    container = ProviderContainer(
      overrides: [
        occurrenceAccessReaderProvider.overrideWithValue(reader),
        occurrenceRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(occurrencesListProvider, (_, _) {});
  });

  test('recarregar a lista não espera nova consulta de vínculos', () async {
    await container.read(occurrencesListProvider.future);

    repository.lat = -11.0;
    container.invalidate(occurrencesListProvider);
    final list = await container
        .read(occurrencesListProvider.future)
        .timeout(const Duration(seconds: 1));

    expect(list.single.lat, -11.0);
    expect(reader.calls, 1);
  });

  test('invalidar os vínculos consulta de novo', () async {
    await container.read(occurrencesListProvider.future);

    container.invalidate(occurrenceShareClientIdsProvider);
    await container.pump();

    expect(reader.calls, 2);
  });
}
