import '../domain/soy_manejo_confirmation.dart';
import '../domain/soy_manejo_schedule.dart';

/// Confirmações do manejo, usadas por produtor e consultor. ADR-068.
abstract interface class ISoyManejoConfirmations {
  /// Usuário da sessão, para a tela dizer "por você".
  String get currentUserId;

  /// Respostas já guardadas no aparelho.
  Future<SoyManejoConfirmationBook> loadAll();

  /// Envia o que falta e baixa as respostas do outro lado. Sem rede, não
  /// lança: o que está no aparelho continua valendo.
  Future<void> refresh();

  /// Registra uma resposta. [drawingId] pode ser o da cópia do vínculo.
  Future<void> answer({
    required String drawingId,
    required String cycleKey,
    required SoyManejoStageKind stage,
    required bool done,
    String? doneDate,
    String? reason,
  });
}
