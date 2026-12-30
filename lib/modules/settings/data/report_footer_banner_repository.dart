import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/html_templates/report_footer_band.dart';
import '../../../core/utils/app_logger.dart';
import '../domain/settings_models.dart';
import 'report_image_banner_store.dart';

/// Arte configurável do rodapé: caminho local, original para reajustar o
/// corte e a posição do corte.
class ReportFooterBannerData {
  final String? path;
  final String? sourcePath;
  final double focusY;

  const ReportFooterBannerData({this.path, this.sourcePath, this.focusY = 0.5});

  bool get hasCustomArt => (path ?? '').trim().isNotEmpty;
}

/// Persiste, corta e sincroniza a arte do rodapé — mesma lógica da faixa do
/// topo, num arquivo à parte para não voltar a violar a REGRA 3 do
/// `arch_check.sh` (limite de 900 linhas por arquivo).
class ReportFooterBannerRepository {
  ReportFooterBannerRepository(
    this._prefs, {
    Future<Uint8List?> Function(String url)? downloadBytes,
  }) : _store = ReportImageBannerStore(
         bucket: _bucket,
         storagePathFor: storagePath,
         filePrefix: 'report_footer_banner',
         aspectRatio: ReportFooterBand.aspectRatio,
         recommendedWidth: ReportFooterBand.recommendedWidth,
         minSharpWidth: ReportFooterBand.minSharpWidth,
         maxBytes: _maxBytes,
         downloadBytes: downloadBytes,
       );

  final SharedPreferences _prefs;
  final ReportImageBannerStore _store;

  static const _bucket = 'report-branding';
  static const _maxBytes = 2 * 1024 * 1024;
  static const _keyPath = 'report_footer_banner_path';
  static const _keySourcePath = 'report_footer_banner_source_path';
  static const _keyFocusY = 'report_footer_banner_focus_y';
  static const _keySyncStatus = 'report_footer_banner_sync_status';

  /// Caminho fixo do rodapé no bucket: um arquivo por usuário.
  static String storagePath(String userId) =>
      '$userId/report_footer_banner.jpg';

  ReportFooterBannerData load() {
    final path = _nonEmpty(_prefs.getString(_keyPath));
    return ReportFooterBannerData(
      path: path,
      sourcePath: path == null
          ? null
          : _nonEmpty(_prefs.getString(_keySourcePath)),
      focusY: _prefs.getDouble(_keyFocusY) ?? 0.5,
    );
  }

  Future<void> save(ReportFooterBannerData data) async {
    await _setOrRemove(_keyPath, data.path);
    await _setOrRemove(
      _keySourcePath,
      data.hasCustomArt ? data.sourcePath : null,
    );
    if (data.hasCustomArt) {
      await _prefs.setDouble(_keyFocusY, data.focusY.clamp(0.0, 1.0));
    } else {
      await _prefs.remove(_keyFocusY);
    }
  }

  String? syncStatus() => _prefs.getString(_keySyncStatus);

  Future<void> markPendingSync() =>
      _prefs.setString(_keySyncStatus, 'pending_sync');

  Future<void> _markSynced() => _prefs.setString(_keySyncStatus, 'synced');

  Future<ReportBannerPickResult> pickAndSave(ImageSource source) async {
    final result = await _store.pickAndSave(source);
    return ReportBannerPickResult(
      path: result.path,
      sourcePath: result.sourcePath,
      error: result.error,
      warning: result.warning,
    );
  }

  Future<ReportBannerPickResult> createFromSource(
    String sourcePath, {
    double focusY = 0.5,
  }) async {
    final result = await _store.createFromSource(sourcePath, focusY: focusY);
    return ReportBannerPickResult(
      path: result.path,
      sourcePath: result.sourcePath,
      error: result.error,
      warning: result.warning,
    );
  }

  Future<void> syncRemote(ReportFooterBannerData data) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      await _store.syncRemote(
        localArtPath: data.path,
        hasCustomArt: data.hasCustomArt,
        userId: user.id,
      );
      await _markSynced();
    } catch (e) {
      AppLogger.warning(
        'Rodapé do relatório salvo no aparelho. Envio pendente.',
        tag: 'Settings',
        error: e,
      );
      await markPendingSync();
    }
  }

  /// Só chama [getApplicationDocumentsDirectory] quando há arte própria
  /// ainda não encontrada localmente — evita o canal de plataforma à toa.
  Future<ReportFooterBannerData> relocateIfNeeded() async {
    final current = load();
    if (!current.hasCustomArt) return current;
    if (_existingLocalFile(current.path) != null) return current;
    try {
      final appDir = await getApplicationDocumentsDirectory();
      return relocateFiles(appDir.path);
    } catch (e) {
      AppLogger.warning(
        'Não deu para reencontrar o rodapé no aparelho.',
        tag: 'Settings',
        error: e,
      );
      return current;
    }
  }

  /// O iOS pode trocar a pasta do app numa atualização: reencontra a arte e
  /// o original na pasta atual.
  Future<ReportFooterBannerData> relocateFiles(String appDirPath) async {
    final current = load();
    if (!current.hasCustomArt) return current;
    if (_existingLocalFile(current.path) != null) return current;
    try {
      final banner = _store.relocate(appDirPath, current.path);
      if (banner == null) return current;
      final source = _store.relocate(appDirPath, current.sourcePath);
      final next = ReportFooterBannerData(
        path: banner,
        sourcePath: source ?? banner,
        focusY: source == null ? 0.5 : current.focusY,
      );
      await save(next);
      return next;
    } catch (e) {
      AppLogger.warning(
        'Não deu para reencontrar o rodapé no aparelho.',
        tag: 'Settings',
        error: e,
      );
      return current;
    }
  }

  /// Aparelho novo: baixa o rodapé salvo na nuvem quando não há um local e
  /// nada local espera envio.
  Future<ReportFooterBannerData> restoreIfNeeded({
    required String? storedUserId,
  }) async {
    final current = load();
    if (_existingLocalFile(current.path) != null) return current;
    if (syncStatus() == 'pending_sync') return current;
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return current;
      if (storedUserId != null &&
          storedUserId.trim().isNotEmpty &&
          storedUserId.trim() != user.id) {
        return current;
      }
      final downloaded = await _store.downloadToLocal(user.id);
      if (downloaded == null) return current;
      await _markSynced();
      final next = ReportFooterBannerData(
        path: downloaded,
        sourcePath: downloaded,
        focusY: 0.5,
      );
      await save(next);
      return next;
    } catch (e) {
      AppLogger.warning(
        'Não deu para baixar o rodapé salvo na nuvem.',
        tag: 'Settings',
        error: e,
      );
      return current;
    }
  }

  String? _existingLocalFile(String? path) {
    final trimmed = path?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed.startsWith('http')) {
      return null;
    }
    return File(trimmed).existsSync() ? trimmed : null;
  }

  static String? _nonEmpty(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  Future<void> _setOrRemove(String key, String? value) async {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed.startsWith('http')) {
      await _prefs.remove(key);
    } else {
      await _prefs.setString(key, trimmed);
    }
  }
}
