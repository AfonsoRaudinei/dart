import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/utils/app_logger.dart';
import '../../data/repositories/marketing_case_views_repository.dart';
import '../../domain/marketing_case_audience.dart';

part 'marketing_case_views_providers.g.dart';

@Riverpod(keepAlive: true)
MarketingCaseViewsRepository marketingCaseViewsRepository(
  MarketingCaseViewsRepositoryRef ref,
) {
  return MarketingCaseViewsRepository();
}

/// Registra a abertura da ficha e, só para o autor, devolve quem viu.
///
/// autoDispose: cada abertura da ficha registra de novo. Falha vira `null`
/// (seção escondida); a ficha nunca depende desta chamada.
@riverpod
Future<MarketingCaseAudience?> marketingCaseView(
  MarketingCaseViewRef ref, {
  required String caseId,
  required bool isAuthor,
}) async {
  final repository = ref.read(marketingCaseViewsRepositoryProvider);
  try {
    await repository.register(caseId);
  } catch (error) {
    _logUnavailable('registro', error);
  }
  if (!isAuthor) return null;
  try {
    return await repository.fetchAudience(caseId);
  } catch (error) {
    _logUnavailable('audiência', error);
    return null;
  }
}

void _logUnavailable(String step, Object error) {
  // Só o tipo: a mensagem do servidor pode citar ids.
  AppLogger.warning(
    'Visualizações do case indisponíveis ($step, ${error.runtimeType})',
    tag: 'MarketingCaseViews',
  );
}
