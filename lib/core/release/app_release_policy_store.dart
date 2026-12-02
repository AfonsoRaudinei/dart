import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_version.dart';
import '../infra/preferences_service.dart';
import '../utils/app_logger.dart';
import 'app_release_policy.dart';

const _timeout = Duration(seconds: 8);

const _kPlatform = 'app_release_platform';
const _kMin = 'app_release_min_version';
const _kLatest = 'app_release_latest_version';
const _kStoreUrl = 'app_release_store_url';
const _kDismissedLatest = 'app_release_dismissed_latest';

/// Linha lida de `public.app_release_policy` para a plataforma atual.
class AppReleasePolicyRow {
  const AppReleasePolicyRow({
    required this.minVersion,
    required this.latestVersion,
    required this.storeUrl,
  });

  final String minVersion;
  final String latestVersion;
  final String storeUrl;
}

/// O que o gate deve mostrar depois da consulta ou do cache.
class AppReleaseView {
  const AppReleaseView({
    this.level = AppReleaseLevel.none,
    this.storeUrl,
    this.latestVersion,
  });

  static const none = AppReleaseView();

  final AppReleaseLevel level;
  final String? storeUrl;
  final String? latestVersion;
}

/// Lê a política da loja. Cache e dispensa ficam no [PreferencesService].
class AppReleasePolicyStore {
  AppReleasePolicyStore({
    required PreferencesService preferences,
    required this.installedVersion,
    required String? platform,
    SupabaseClient? client,
  }) : _preferences = preferences,
       _platform = platform,
       _client = client;

  final PreferencesService _preferences;
  final String installedVersion;
  final String? _platform;
  final SupabaseClient? _client;

  /// Bloqueio já gravado para esta versão instalada, sem ir à rede.
  AppReleaseView peekOfflineHard() {
    if (!_isStorePlatform) return AppReleaseView.none;
    final cached = _readCache();
    final level = resolveAppRelease(
      installed: installedVersion,
      remoteAvailable: false,
      remoteMin: null,
      remoteLatest: null,
      cachedMin: cached?.minVersion,
      cachedLatest: cached?.latestVersion,
      dismissedLatest: null,
    );
    if (level != AppReleaseLevel.hard || cached == null) {
      return AppReleaseView.none;
    }
    return AppReleaseView(
      level: AppReleaseLevel.hard,
      storeUrl: cached.storeUrl,
      latestVersion: cached.latestVersion,
    );
  }

  Future<AppReleaseView> load() async {
    if (!_isStorePlatform) return AppReleaseView.none;

    final cached = _readCache();
    AppReleasePolicyRow? remote;
    var remoteAvailable = false;
    try {
      remote = await _fetch().timeout(_timeout);
      remoteAvailable = true;
    } catch (error) {
      AppLogger.warning(
        'Política de versão indisponível — falha aberta, salvo bloqueio já cacheado',
        tag: 'AppRelease',
        error: error,
      );
    }

    if (remoteAvailable && remote != null) {
      try {
        await _saveCache(remote);
      } catch (error) {
        AppLogger.warning(
          'Não foi possível gravar o cache da política de versão',
          tag: 'AppRelease',
          error: error,
        );
      }
    }

    final level = resolveAppRelease(
      installed: installedVersion,
      remoteAvailable: remoteAvailable,
      remoteMin: remote?.minVersion,
      remoteLatest: remote?.latestVersion,
      cachedMin: cached?.minVersion,
      cachedLatest: cached?.latestVersion,
      dismissedLatest: _preferences.getString(_kDismissedLatest),
    );
    if (level == AppReleaseLevel.none) return AppReleaseView.none;

    final source = remoteAvailable ? remote : cached;
    return AppReleaseView(
      level: level,
      storeUrl: source?.storeUrl,
      latestVersion: remoteAvailable
          ? remote?.latestVersion
          : cached?.latestVersion,
    );
  }

  /// Grava a `latest_version` dispensada. O aviso volta quando ela mudar.
  Future<void> dismissLatest(String latestVersion) {
    return _preferences.setString(_kDismissedLatest, latestVersion);
  }

  bool get _isStorePlatform => _platform == 'ios' || _platform == 'android';

  Future<AppReleasePolicyRow?> _fetch() async {
    final platform = _platform;
    final client = _client;
    if (platform == null || client == null) {
      throw StateError('Consulta de versão sem plataforma ou cliente');
    }
    final data = await client
        .from('app_release_policy')
        .select('min_version, latest_version, store_url')
        .eq('platform', platform)
        .maybeSingle();
    if (data == null) return null;
    final minVersion = data['min_version'];
    final latestVersion = data['latest_version'];
    final storeUrl = data['store_url'];
    if (minVersion is! String ||
        latestVersion is! String ||
        storeUrl is! String) {
      throw const FormatException('Linha de app_release_policy incompleta');
    }
    return AppReleasePolicyRow(
      minVersion: minVersion,
      latestVersion: latestVersion,
      storeUrl: storeUrl,
    );
  }

  AppReleasePolicyRow? _readCache() {
    if (_preferences.getString(_kPlatform) != _platform) return null;
    final minVersion = _preferences.getString(_kMin);
    final latestVersion = _preferences.getString(_kLatest);
    final storeUrl = _preferences.getString(_kStoreUrl);
    if (minVersion == null || latestVersion == null || storeUrl == null) {
      return null;
    }
    return AppReleasePolicyRow(
      minVersion: minVersion,
      latestVersion: latestVersion,
      storeUrl: storeUrl,
    );
  }

  Future<void> _saveCache(AppReleasePolicyRow row) async {
    final platform = _platform;
    if (platform == null) return;
    await _preferences.setString(_kPlatform, platform);
    await _preferences.setString(_kMin, row.minVersion);
    await _preferences.setString(_kLatest, row.latestVersion);
    await _preferences.setString(_kStoreUrl, row.storeUrl);
  }
}

String? _currentStorePlatform() {
  if (Platform.isIOS) return 'ios';
  if (Platform.isAndroid) return 'android';
  return null;
}

final appReleasePolicyStoreProvider = Provider<AppReleasePolicyStore>((ref) {
  return AppReleasePolicyStore(
    preferences: ref.watch(preferencesServiceProvider),
    installedVersion: kAppVersion,
    platform: _currentStorePlatform(),
    client: Supabase.instance.client,
  );
});
