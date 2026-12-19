/// Lançada quando o arquivo SQLite local tem schema mais novo que o app.
///
/// O banco **não** é apagado. O boot deve bloquear a abertura e pedir
/// para reinstalar a versão mais recente.
class DatabaseSchemaDowngradeException implements Exception {
  const DatabaseSchemaDowngradeException({
    required this.oldVersion,
    required this.newVersion,
  });

  /// Versão gravada no arquivo `soloforte.db`.
  final int oldVersion;

  /// Versão de schema que este binário sabe abrir.
  final int newVersion;

  @override
  String toString() =>
      'DatabaseSchemaDowngradeException(oldVersion: $oldVersion, newVersion: $newVersion)';
}
