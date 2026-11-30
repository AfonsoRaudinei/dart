import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/soy_manejo_confirmation.dart';
import 'i_soy_manejo_confirmations.dart';

final soyManejoConfirmationsProvider = Provider<ISoyManejoConfirmations>((ref) {
  throw UnimplementedError(
    'soyManejoConfirmationsProvider: registrar o adapter no ProviderScope.',
  );
});

/// Respostas guardadas no aparelho. Sem leitura, a tela trata como sem
/// resposta: a ação fica aguardando, nunca concluída.
final soyManejoConfirmationBookProvider =
    FutureProvider.autoDispose<SoyManejoConfirmationBook>((ref) async {
      try {
        return await ref.watch(soyManejoConfirmationsProvider).loadAll();
      } catch (_) {
        return SoyManejoConfirmationBook.empty();
      }
    });
