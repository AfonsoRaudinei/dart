import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/estoque_repository.dart';

final estoqueRepositoryProvider = Provider<EstoqueRepository>((ref) {
  return EstoqueRepository();
});

class EstoqueListaNotifier extends AsyncNotifier<List<EstoqueItemComSaldo>> {
  @override
  Future<List<EstoqueItemComSaldo>> build() {
    return ref.watch(estoqueRepositoryProvider).listarComSaldo();
  }

  Future<void> recarregar() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(estoqueRepositoryProvider).listarComSaldo(),
    );
  }
}

final estoqueListaProvider =
    AsyncNotifierProvider<EstoqueListaNotifier, List<EstoqueItemComSaldo>>(
      EstoqueListaNotifier.new,
    );
