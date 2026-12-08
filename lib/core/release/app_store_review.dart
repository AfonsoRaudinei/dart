/// Versão de marketing (`major.minor.patch`), sem o número de build.
String marketingVersion(String version) {
  final trimmed = version.trim();
  final plus = trimmed.indexOf('+');
  if (plus < 0) return trimmed;
  return trimmed.substring(0, plus).trim();
}

/// Pede no máximo uma vez por versão de marketing (major.minor.patch),
/// só depois de duas visitas concluídas.
/// A Apple ainda limita a três vezes em 365 dias.
bool shouldRequestAppStoreReview({
  required int completedVisits,
  required String installedVersion,
  String? requestedVersion,
}) {
  if (completedVisits < 2) return false;
  final installed = marketingVersion(installedVersion);
  if (installed.isEmpty) return false;
  final requested = marketingVersion(requestedVersion ?? '');
  if (requested.isNotEmpty && installed == requested) return false;
  return true;
}
