/// Nível da política de versão da loja.
///
/// [hard] bloqueia. [soft] só avisa. [none] deixa seguir.
enum AppReleaseLevel { none, soft, hard }

/// Decide aviso ou bloqueio sem Flutter e sem rede.
///
/// Compara só `major.minor.patch`. Ignora o que vier depois de `+`.
/// Versão instalada ou remota ilegível cai em [AppReleaseLevel.none].
/// Sem rede, o bloqueio só permanece se o cache já exigia esta instalação.
/// Cache de `latest` não reabre o aviso leve.
/// Dispensa esconde o aviso desta `latest` até ela mudar. [hard] não dispensa.
AppReleaseLevel resolveAppRelease({
  required String installed,
  required bool remoteAvailable,
  required String? remoteMin,
  required String? remoteLatest,
  required String? cachedMin,
  required String? cachedLatest,
  required String? dismissedLatest,
}) {
  if (!remoteAvailable) {
    return _offline(
      installed: installed,
      cachedMinVersion: cachedMin,
      cachedLatestVersion: cachedLatest,
    );
  }
  if (remoteMin == null || remoteLatest == null) {
    return AppReleaseLevel.none;
  }
  final level = _online(
    installed: installed,
    minVersion: remoteMin,
    latestVersion: remoteLatest,
  );
  if (level == AppReleaseLevel.soft && dismissedLatest == remoteLatest) {
    return AppReleaseLevel.none;
  }
  return level;
}

class _SemVer {
  const _SemVer(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;
}

_SemVer? _parse(String raw) {
  final core = raw.split('+').first.trim();
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(core);
  if (match == null) return null;
  return _SemVer(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
}

int _compare(_SemVer a, _SemVer b) {
  if (a.major != b.major) return a.major.compareTo(b.major);
  if (a.minor != b.minor) return a.minor.compareTo(b.minor);
  return a.patch.compareTo(b.patch);
}

AppReleaseLevel _online({
  required String installed,
  required String minVersion,
  required String latestVersion,
}) {
  final installedV = _parse(installed);
  final minV = _parse(minVersion);
  final latestV = _parse(latestVersion);
  if (installedV == null || minV == null || latestV == null) {
    return AppReleaseLevel.none;
  }
  if (_compare(installedV, minV) < 0) return AppReleaseLevel.hard;
  if (_compare(installedV, latestV) < 0) return AppReleaseLevel.soft;
  return AppReleaseLevel.none;
}

/// Sem rede: hard só se o mínimo cacheado está acima da instalada.
/// [cachedLatestVersion] não reabre o aviso, mesmo quando está acima.
AppReleaseLevel _offline({
  required String installed,
  required String? cachedMinVersion,
  required String? cachedLatestVersion,
}) {
  final installedV = _parse(installed);
  final minV = cachedMinVersion == null ? null : _parse(cachedMinVersion);
  if (installedV != null && minV != null && _compare(installedV, minV) < 0) {
    return AppReleaseLevel.hard;
  }
  // cachedLatestVersion acima da instalada não reabre o aviso.
  return AppReleaseLevel.none;
}
