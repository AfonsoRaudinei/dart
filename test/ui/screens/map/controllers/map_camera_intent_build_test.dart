import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';

/// A tela do mapa arma o intent dentro do próprio build, com o listener do
/// viewport já montado. Foi o caso de "No mapa" a partir de outra tela.
class _MapaComListener extends ConsumerWidget {
  const _MapaComListener(this.destino);

  final bool destino;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.read(explicitMapCameraIntentProvider).armed = destino;
    return Consumer(
      builder: (context, ref, _) {
        ref.watch(explicitMapCameraIntentProvider);
        return const SizedBox.shrink();
      },
    );
  }
}

void main() {
  testWidgets('armar o intent no build não quebra o mapa já montado', (
    tester,
  ) async {
    final destino = ValueNotifier(false);
    addTearDown(destino.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: ValueListenableBuilder<bool>(
          valueListenable: destino,
          builder: (_, value, _) => _MapaComListener(value),
        ),
      ),
    );

    destino.value = true;
    await tester.pump();

    expect(tester.takeException(), isNull);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(_MapaComListener)),
    );
    expect(container.read(explicitMapCameraIntentProvider).armed, isTrue);
  });
}
