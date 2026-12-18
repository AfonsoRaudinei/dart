/// Cópia própria de talhão compartilhado com outro consultor. ADR-079.
///
/// Consultoria pede a gravação. Drawing é o dono da tabela `drawings`.
abstract interface class IDrawingOwnedCopyWriter {
  /// Grava a cópia com id novo, sem prefixo `vinc_`. Devolve o id local.
  Future<String?> insertOwnedSharedCopy({
    required Map<String, dynamic> sourceDrawing,
    required String localDrawingId,
    required String localClientId,
    String? localFarmId,
    required String userId,
  });
}
