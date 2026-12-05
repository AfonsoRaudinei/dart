import 'occurrence.dart';

/// Quem pode alterar a ocorrência. Abrir e enviar o relatório não passa por
/// aqui: qualquer conta que enxerga a ocorrência pode.
class OccurrenceVisibility {
  const OccurrenceVisibility._();

  /// Cópia do vínculo/outra conta, ou `user_id` de outro autor → só ver e enviar.
  static bool isEditableByCurrentUser(
    Occurrence occurrence,
    String currentUserId,
  ) {
    if (occurrence.cachedByUserId != null) return false;
    final owner = occurrence.ownerUserId?.trim() ?? '';
    if (owner.isEmpty) return true;
    return owner == currentUserId.trim();
  }
}