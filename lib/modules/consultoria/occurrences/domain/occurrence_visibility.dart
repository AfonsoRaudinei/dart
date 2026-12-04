import 'occurrence.dart';

/// Quem pode editar ou abrir o relatório HTML da ocorrência.
class OccurrenceVisibility {
  const OccurrenceVisibility._();

  /// Cópia do vínculo/outra conta, ou `user_id` de outro autor → só ficha no sheet.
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