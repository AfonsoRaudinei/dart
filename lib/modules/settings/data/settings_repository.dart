import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/html_templates/report_header_band.dart';
import '../../../core/session/local_session_identity.dart';
import '../../../core/utils/app_logger.dart';
import '../domain/settings_models.dart';
import 'app_storage_usage.dart';
import 'report_banner_crop.dart';
import 'report_footer_banner_repository.dart';

class SettingsRepository {
  final SharedPreferences _prefs;
  final Future<Uint8List?> Function(String url)? downloadBytes;
  late final ReportFooterBannerRepository _footerBanner =
      ReportFooterBannerRepository(_prefs, downloadBytes: downloadBytes);

  SettingsRepository(this._prefs, {this.downloadBytes});

  static const _keyProfileImage = 'profile_image_path';
  static const _keyUseAsAppIcon = 'profile_use_as_icon';
  static const _keyReportBrandName = 'report_brand_name';
  static const _keyReportLogoPath = 'report_logo_path';
  static const _keyReportLogoRemoteUrl = 'report_logo_remote_url';
  static const _keyReportLogoUploadedAt = 'report_logo_uploaded_at';
  static const _keyReportLogoSyncStatus = 'report_logo_sync_status';
  static const _keyReportLogoUserId = 'report_logo_user_id';
  static const _keyReportBannerPath = 'report_banner_path';
  static const _keyReportBannerSourcePath = 'report_banner_source_path';
  static const _keyReportBannerFocusY = 'report_banner_focus_y';
  static const _keyReportLogoOnBanner = 'report_logo_on_banner';
  static const _keyReportLogoScale = 'report_logo_scale';
  static const _keyReportBannerSyncStatus = 'report_banner_sync_status';
  static const _reportBrandingBucket = 'report-branding';

  /// Caminho fixo da faixa no bucket: um arquivo por usuário, sem coluna nova
  /// em `perfis`. As políticas do bucket já limitam à pasta `auth.uid()`.
  static String reportBannerStoragePath(String userId) =>
      '$userId/report_banner.jpg';
  static const reportLogoMaxBytes = 2 * 1024 * 1024;
  static const reportLogoMinSideRecommended = 128;
  // Theme keys
  static const _keyTheme = 'app_theme_mode'; // 'green', 'blue', 'black'

  ProfileState loadProfile() {
    final path = _prefs.getString(_keyProfileImage);
    final useAsIcon = _prefs.getBool(_keyUseAsAppIcon) ?? false;
    return ProfileState(imagePath: path, useAsAppIcon: useAsIcon);
  }

  Future<void> saveProfile(ProfileState profile) async {
    if (profile.imagePath != null) {
      await _prefs.setString(_keyProfileImage, profile.imagePath!);
    } else {
      await _prefs.remove(_keyProfileImage);
    }
    await _prefs.setBool(_keyUseAsAppIcon, profile.useAsAppIcon);
  }

  ReportBrandingState loadReportBranding() {
    final storedUserId = _prefs.getString(_keyReportLogoUserId)?.trim();
    if (_belongsToAnotherUser(storedUserId) ||
        _legacyUntrustedForActiveUser(storedUserId)) {
      return const ReportBrandingState();
    }

    final storedPath = _prefs.getString(_keyReportLogoPath)?.trim();
    final storedRemote = _prefs.getString(_keyReportLogoRemoteUrl)?.trim();
    final uploadedRaw = _prefs.getString(_keyReportLogoUploadedAt);
    final isRemotePath = storedPath != null && storedPath.startsWith('http');
    final localPath =
        (!isRemotePath && storedPath != null && storedPath.isNotEmpty)
        ? storedPath
        : null;
    final remoteUrl = (storedRemote != null && storedRemote.isNotEmpty)
        ? storedRemote
        : (isRemotePath ? storedPath : null);
    final footerBanner = _footerBanner.load();

    return ReportBrandingState(
      brandName: _prefs.getString(_keyReportBrandName),
      logoPath: localPath,
      localPath: localPath,
      remoteUrl: remoteUrl,
      uploadedAt: uploadedRaw == null || uploadedRaw.isEmpty
          ? null
          : DateTime.tryParse(uploadedRaw)?.toLocal(),
      syncStatus: _prefs.getString(_keyReportLogoSyncStatus),
      userId: storedUserId,
      bannerPath: _nonEmpty(_prefs.getString(_keyReportBannerPath)),
      bannerSourcePath: _nonEmpty(
        _prefs.getString(_keyReportBannerSourcePath),
      ),
      bannerFocusY: _prefs.getDouble(_keyReportBannerFocusY) ?? 0.5,
      logoOnBanner: _prefs.getBool(_keyReportLogoOnBanner) ?? true,
      logoScale: _prefs.getDouble(_keyReportLogoScale) ?? 1.0,
      footerBannerPath: footerBanner.path,
      footerBannerSourcePath: footerBanner.sourcePath,
      footerBannerFocusY: footerBanner.focusY,
    );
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

  /// Grava a marca no aparelho. Não espera a rede e não troca o path local
  /// pela URL pública.
  Future<ReportBrandingState> saveReportBranding(
    ReportBrandingState branding,
  ) async {
    final brandName = branding.brandName?.trim();
    if (brandName != null && brandName.isNotEmpty) {
      await _prefs.setString(_keyReportBrandName, brandName);
    } else {
      await _prefs.remove(_keyReportBrandName);
    }

    final localPath = _localLogoPath(branding);
    if (localPath != null) {
      await _prefs.setString(_keyReportLogoPath, localPath);
    } else {
      await _prefs.remove(_keyReportLogoPath);
    }

    final remoteUrl = branding.remoteUrl?.trim();
    if (remoteUrl != null && remoteUrl.isNotEmpty) {
      await _prefs.setString(_keyReportLogoRemoteUrl, remoteUrl);
    } else if (localPath == null) {
      await _prefs.remove(_keyReportLogoRemoteUrl);
    }

    if (localPath != null) {
      final uploadedAt = branding.uploadedAt ?? DateTime.now();
      await _prefs.setString(
        _keyReportLogoUploadedAt,
        uploadedAt.toUtc().toIso8601String(),
      );
    } else {
      await _prefs.remove(_keyReportLogoUploadedAt);
    }

    final activeUserId = LocalSessionIdentity.resolveUserId().trim();
    final incomingUserId = branding.userId?.trim() ?? '';
    final userId = activeUserId.isNotEmpty ? activeUserId : incomingUserId;
    if (userId.isNotEmpty) {
      await _prefs.setString(_keyReportLogoUserId, userId);
    }

    final syncStatus =
        branding.syncStatus ??
        (localPath == null && (remoteUrl == null || remoteUrl.isEmpty)
            ? null
            : 'pending_sync');
    if (syncStatus != null && syncStatus.isNotEmpty) {
      await _prefs.setString(_keyReportLogoSyncStatus, syncStatus);
    } else {
      await _prefs.remove(_keyReportLogoSyncStatus);
    }

    await _setOrRemove(_keyReportBannerPath, branding.bannerPath);
    await _setOrRemove(
      _keyReportBannerSourcePath,
      branding.hasCustomBanner ? branding.bannerSourcePath : null,
    );
    if (branding.hasCustomBanner) {
      await _prefs.setDouble(
        _keyReportBannerFocusY,
        branding.bannerFocusY.clamp(0.0, 1.0),
      );
    } else {
      await _prefs.remove(_keyReportBannerFocusY);
    }
    if (branding.logoOnBanner) {
      await _prefs.remove(_keyReportLogoOnBanner);
    } else {
      await _prefs.setBool(_keyReportLogoOnBanner, false);
    }

    if (branding.logoScale == 1.0) {
      await _prefs.remove(_keyReportLogoScale);
    } else {
      await _prefs.setDouble(
        _keyReportLogoScale,
        branding.logoScale.clamp(
          ReportHeaderBand.minLogoScale,
          ReportHeaderBand.maxLogoScale,
        ),
      );
    }

    await _footerBanner.save(
      ReportFooterBannerData(
        path: branding.footerBannerPath,
        sourcePath: branding.hasCustomFooterBanner
            ? branding.footerBannerSourcePath
            : null,
        focusY: branding.footerBannerFocusY,
      ),
    );

    return loadReportBranding();
  }

  // ── Faixa do rodapé ───────────────────────────────────────────────────
  // Pick/corte/sync síncronos ficam direto em [footerBanner] — só a
  // orquestração que depende de [loadReportBranding] mora aqui.

  ReportFooterBannerRepository get footerBanner => _footerBanner;

  Future<ReportBrandingState> relocateReportFooterBannerFiles() async {
    await _footerBanner.relocateIfNeeded();
    return loadReportBranding();
  }

  Future<ReportBrandingState> restoreReportFooterBannerIfNeeded() async {
    final current = loadReportBranding();
    await _footerBanner.restoreIfNeeded(storedUserId: current.userId);
    return loadReportBranding();
  }

  /// Situação do envio da faixa ao bucket: `pending_sync` ou `synced`.
  String? loadReportBannerSyncStatus() =>
      _prefs.getString(_keyReportBannerSyncStatus);

  Future<void> markReportBannerPendingSync() =>
      _prefs.setString(_keyReportBannerSyncStatus, 'pending_sync');

  /// Escolhe a arte da faixa, guarda o original e grava o corte centrado.
  Future<ReportBannerPickResult> pickAndSaveReportBanner(
    ImageSource source,
  ) async {
    // `imageQuality` faz o picker entregar JPEG (HEIC do iPhone incluso) e
    // `maxWidth` evita decodificar foto de 48 MP no aparelho.
    final picked = await _pickImage(source, maxWidth: 4000, imageQuality: 95);
    if (picked == null) return const ReportBannerPickResult();
    final sourcePath = await _copyPickedImage(
      picked,
      prefix: 'report_banner_src',
      forceJpg: false,
    );
    final result = await createReportBannerFromSource(sourcePath);
    if (result.path == null) await discardLocalFile(sourcePath);
    return result;
  }

  /// Corta [sourcePath] na proporção da faixa, na altura [focusY], e grava o
  /// JPEG resultante em Documents. Não altera as preferências.
  Future<ReportBannerPickResult> createReportBannerFromSource(
    String sourcePath, {
    double focusY = 0.5,
  }) async {
    const unreadable = ReportBannerPickResult(
      error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
    );
    final file = File(sourcePath);
    if (!await file.exists()) return unreadable;
    final ReportBannerCrop? crop;
    try {
      crop = await compute(
        cropReportBanner,
        ReportBannerCropRequest(await file.readAsBytes(), focusY: focusY),
      );
    } catch (_) {
      return unreadable;
    }
    if (crop == null) return unreadable;
    if (crop.jpeg.lengthInBytes > reportLogoMaxBytes) {
      return const ReportBannerPickResult(
        error: 'Essa arte ficou grande demais. Escolha outra imagem.',
      );
    }

    final appDir = await getApplicationDocumentsDirectory();
    final saved = File(
      '${appDir.path}/report_banner_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await saved.writeAsBytes(crop.jpeg, flush: true);
    return ReportBannerPickResult(
      path: saved.path,
      sourcePath: sourcePath,
      warning: crop.sourceCropWidth < ReportHeaderBand.minSharpWidth
          ? 'Essa arte é pequena e pode ficar sem nitidez. Prefira '
                '${ReportHeaderBand.recommendedWidth} × '
                '${ReportHeaderBand.recommendedHeight} px.'
          : null,
    );
  }

  /// Apaga um arquivo local que deixou de ser usado (arte trocada).
  Future<void> discardLocalFile(String? path) async {
    final local = path?.trim();
    if (local == null || local.isEmpty || local.startsWith('http')) return;
    try {
      final file = File(local);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Arquivo órfão em Documents não quebra o relatório.
    }
  }

  /// Envia a faixa ao bucket (ou a remove, se o usuário voltou ao padrão).
  /// Falha de rede deixa `pending_sync` para a próxima abertura.
  Future<void> syncReportBannerRemote(ReportBrandingState branding) async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final storage = client.storage.from(_reportBrandingBucket);
      final storagePath = reportBannerStoragePath(user.id);
      final local = _existingLocalFile(branding.bannerPath);
      if (local != null) {
        await storage.upload(
          storagePath,
          File(local),
          fileOptions: const FileOptions(
            cacheControl: '60',
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );
      } else if (!branding.hasCustomBanner) {
        await storage.remove([storagePath]);
      }
      await _prefs.setString(_keyReportBannerSyncStatus, 'synced');
    } catch (e) {
      AppLogger.warning(
        'Faixa do relatório salva no aparelho. Envio pendente.',
        tag: 'Settings',
        error: e,
      );
      await markReportBannerPendingSync();
    }
  }

  /// O iOS pode trocar a pasta do app numa atualização. O path gravado fica
  /// velho, mas o arquivo continua em Documents com o mesmo nome. Aponta a
  /// faixa e o original para a pasta atual, para não perder o original.
  Future<ReportBrandingState> relocateReportBannerFiles() async {
    final current = loadReportBranding();
    if (!current.hasCustomBanner) return current;
    if (_existingLocalFile(current.bannerPath) != null) return current;
    try {
      final appDir = await getApplicationDocumentsDirectory();
      String? relocate(String? path) {
        if (path == null) return null;
        final name = path.split('/').last;
        if (name.isEmpty) return null;
        final candidate = File('${appDir.path}/$name');
        return candidate.existsSync() ? candidate.path : null;
      }

      final banner = relocate(current.bannerPath);
      if (banner == null) return current;
      final source = relocate(current.bannerSourcePath);
      return saveReportBranding(
        current.copyWith(
          bannerPath: banner,
          bannerSourcePath: source ?? banner,
          bannerFocusY: source == null ? 0.5 : current.bannerFocusY,
        ),
      );
    } catch (e) {
      AppLogger.warning(
        'Não deu para reencontrar a faixa no aparelho.',
        tag: 'Settings',
        error: e,
      );
      return current;
    }
  }

  /// Aparelho novo: baixa a faixa salva na nuvem quando não há uma local e
  /// nada local espera envio.
  Future<ReportBrandingState> restoreReportBannerIfNeeded() async {
    final current = loadReportBranding();
    if (_existingLocalFile(current.bannerPath) != null) return current;
    if (loadReportBannerSyncStatus() == 'pending_sync') return current;
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return current;
      final storedUserId = current.userId?.trim() ?? '';
      if (storedUserId.isNotEmpty && storedUserId != user.id) return current;
      final publicUrl = client.storage
          .from(_reportBrandingBucket)
          .getPublicUrl(reportBannerStoragePath(user.id));
      final url =
          '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
      final bytes = downloadBytes != null
          ? await downloadBytes!(url)
          : await _httpDownload(url);
      if (bytes == null || bytes.isEmpty) return current;
      if (bytes.lengthInBytes > reportLogoMaxBytes) return current;
      if (img.decodeImage(bytes) == null) return current;

      final appDir = await getApplicationDocumentsDirectory();
      final file = File(
        '${appDir.path}/report_banner_${user.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(bytes, flush: true);
      await _prefs.setString(_keyReportBannerSyncStatus, 'synced');
      return saveReportBranding(
        current.copyWith(
          bannerPath: file.path,
          bannerSourcePath: file.path,
          bannerFocusY: 0.5,
          userId: user.id,
        ),
      );
    } catch (e) {
      AppLogger.warning(
        'Não deu para baixar a faixa salva na nuvem.',
        tag: 'Settings',
        error: e,
      );
      return current;
    }
  }

  Future<ReportBrandingState> syncReportBrandingRemote(
    ReportBrandingState branding,
  ) async {
    try {
      final remoteUrl = await _syncReportBrandingRemote(branding);
      final localPath = _localLogoPath(branding);
      if (localPath == null) {
        await _prefs.remove(_keyReportLogoRemoteUrl);
        await _prefs.remove(_keyReportLogoPath);
        await _prefs.setString(_keyReportLogoSyncStatus, 'synced');
        return loadReportBranding();
      }

      await saveReportBranding(
        branding.copyWith(
          logoPath: localPath,
          localPath: localPath,
          remoteUrl: remoteUrl,
          syncStatus: (remoteUrl == null || remoteUrl.isEmpty)
              ? 'pending_sync'
              : 'synced',
        ),
      );
      return loadReportBranding();
    } catch (e) {
      AppLogger.warning(
        'Marca de relatório salva localmente. Sync pendente.',
        tag: 'Settings',
        error: e,
      );
      await _prefs.setString(_keyReportLogoSyncStatus, 'pending_sync');
      return loadReportBranding();
    }
  }

  Future<ReportBrandingState?> loadRemoteReportBranding() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return null;

      final row = await client
          .from('perfis')
          .select('report_brand_name, report_logo_url')
          .eq('id', user.id)
          .maybeSingle();
      if (row == null) return null;

      final remoteUrl = (row['report_logo_url'] as String?)?.trim();
      final brandName = (row['report_brand_name'] as String?)?.trim();
      final current = loadReportBranding();
      final storedUserId = current.userId?.trim() ?? '';
      if (_belongsToAnotherUser(storedUserId) || storedUserId.isEmpty) {
        if (remoteUrl != null && remoteUrl.isNotEmpty) {
          final downloaded = await downloadReportLogo(remoteUrl, user.id);
          if (downloaded != null) {
            await saveReportBranding(
              ReportBrandingState(
                brandName: brandName,
                logoPath: downloaded,
                localPath: downloaded,
                remoteUrl: remoteUrl,
                uploadedAt: DateTime.now(),
                syncStatus: 'synced',
                userId: user.id,
              ),
            );
            return loadReportBranding();
          }
        }
        await saveReportBranding(
          ReportBrandingState(
            brandName: brandName,
            remoteUrl: remoteUrl,
            syncStatus: 'synced',
            userId: user.id,
          ),
        );
        return loadReportBranding();
      }
      final localFile = _existingLocalFile(current.logoPath);

      if (localFile != null) {
        final kept = current.copyWith(
          brandName: (brandName != null && brandName.isNotEmpty)
              ? brandName
              : current.brandName,
          remoteUrl: (remoteUrl != null && remoteUrl.isNotEmpty)
              ? remoteUrl
              : current.remoteUrl,
          userId: user.id,
        );
        await saveReportBranding(kept);
        return loadReportBranding();
      }

      if (remoteUrl != null && remoteUrl.isNotEmpty) {
        final downloaded = await downloadReportLogo(remoteUrl, user.id);
        if (downloaded != null) {
          final restored = ReportBrandingState(
            brandName: brandName,
            logoPath: downloaded,
            localPath: downloaded,
            remoteUrl: remoteUrl,
            uploadedAt: DateTime.now(),
            syncStatus: 'synced',
            userId: user.id,
            bannerPath: current.bannerPath,
            bannerSourcePath: current.bannerSourcePath,
            bannerFocusY: current.bannerFocusY,
            logoOnBanner: current.logoOnBanner,
            logoScale: current.logoScale,
          );
          await saveReportBranding(restored);
          return loadReportBranding();
        }
      }

      final fallback = current.copyWith(
        brandName: brandName,
        remoteUrl: remoteUrl,
        userId: user.id,
      );
      await saveReportBranding(fallback);
      return loadReportBranding();
    } catch (e) {
      AppLogger.warning(
        'Falha ao carregar marca remota de relatório',
        tag: 'Settings',
        error: e,
      );
      return null;
    }
  }

  Future<String?> downloadReportLogo(String remoteUrl, String userId) async {
    try {
      final bytes = downloadBytes != null
          ? await downloadBytes!(remoteUrl)
          : await _httpDownload(remoteUrl);
      if (bytes == null || bytes.isEmpty) return null;
      if (bytes.lengthInBytes > reportLogoMaxBytes) return null;

      final ext = _extensionFromUrl(remoteUrl);
      final appDir = await getApplicationDocumentsDirectory();
      final fileName =
          'report_logo_${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final file = File('${appDir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (e) {
      AppLogger.warning(
        'Não deu para baixar o logo salvo na nuvem.',
        tag: 'Settings',
        error: e,
      );
      return null;
    }
  }

  /// Restore local quando só existe URL remota (aparelho novo / prefs legado).
  Future<ReportBrandingState> restoreLocalLogoIfNeeded() async {
    final storedUserId = _prefs.getString(_keyReportLogoUserId)?.trim();
    if (_legacyUntrustedForActiveUser(storedUserId) ||
        _belongsToAnotherUser(storedUserId)) {
      return loadReportBranding();
    }

    final current = loadReportBranding();
    if (_existingLocalFile(current.logoPath) != null) return current;

    final remoteUrl = current.remoteUrl?.trim();
    if (remoteUrl == null || remoteUrl.isEmpty) return current;

    final userId = (current.userId ?? LocalSessionIdentity.resolveUserId())
        .trim();
    final downloaded = await downloadReportLogo(
      remoteUrl,
      userId.isEmpty ? 'local' : userId,
    );
    if (downloaded == null) return current;

    return saveReportBranding(
      current.copyWith(
        logoPath: downloaded,
        localPath: downloaded,
        uploadedAt: current.uploadedAt ?? DateTime.now(),
        syncStatus: 'synced',
      ),
    );
  }

  String loadTheme() {
    return _prefs.getString(_keyTheme) ?? 'green';
  }

  Future<void> saveTheme(String theme) async {
    await _prefs.setString(_keyTheme, theme);
  }

  Future<String?> pickAndSaveImage(ImageSource source) async {
    final picked = await _pickImage(source);
    if (picked == null) return null;
    return _copyPickedImage(picked, prefix: 'profile_pic', forceJpg: true);
  }

  Future<ReportLogoPickResult> pickAndSaveReportLogo(ImageSource source) async {
    final picked = await _pickImage(source);
    if (picked == null) return const ReportLogoPickResult();

    final validation = await validateReportLogoFile(picked.path);
    if (validation.error != null) {
      return ReportLogoPickResult(error: validation.error);
    }

    final saved = await _copyPickedImage(
      picked,
      prefix: 'report_logo',
      forceJpg: false,
    );
    return ReportLogoPickResult(path: saved, warning: validation.warning);
  }

  /// Valida png/jpg, tamanho máximo e dimensão mínima recomendada.
  static Future<ReportLogoPickResult> validateReportLogoFile(
    String path,
  ) async {
    final ext = _fileExtension(path);
    if (ext != 'png' && ext != 'jpg' && ext != 'jpeg') {
      return const ReportLogoPickResult(error: 'Use um logo em PNG ou JPG.');
    }

    final file = File(path);
    if (!await file.exists()) {
      return const ReportLogoPickResult(
        error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
      );
    }

    final size = await file.length();
    if (size > reportLogoMaxBytes) {
      return const ReportLogoPickResult(
        error: 'O logo precisa ter no máximo 2 MB. Escolha um arquivo menor.',
      );
    }

    try {
      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) {
        return const ReportLogoPickResult(
          error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
        );
      }
      final minSide = decoded.width < decoded.height
          ? decoded.width
          : decoded.height;
      if (minSide < reportLogoMinSideRecommended) {
        return const ReportLogoPickResult(
          warning:
              'Esse logo é pequeno. Prefira uma imagem com pelo menos 128 px de lado.',
        );
      }
    } catch (_) {
      return const ReportLogoPickResult(
        error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
      );
    }

    return const ReportLogoPickResult();
  }

  Future<String?> _syncReportBrandingRemote(
    ReportBrandingState branding,
  ) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return branding.remoteUrl;

    final localPath = _localLogoPath(branding);
    String? logoUrl = branding.remoteUrl?.trim();
    if (localPath != null && File(localPath).existsSync()) {
      logoUrl = await _uploadReportLogo(localPath, user.id);
    } else if (localPath == null) {
      logoUrl = null;
    }

    await client
        .from('perfis')
        .update({
          'report_brand_name': branding.brandName?.trim(),
          'report_logo_url': logoUrl,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', user.id);

    return logoUrl;
  }

  Future<String> _uploadReportLogo(String localPath, String userId) async {
    final ext = _fileExtension(localPath);
    final safeExt = (ext == 'png') ? 'png' : 'jpg';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    final storagePath = '$userId/$fileName';
    final contentType = safeExt == 'png' ? 'image/png' : 'image/jpeg';

    await Supabase.instance.client.storage
        .from(_reportBrandingBucket)
        .upload(
          storagePath,
          File(localPath),
          fileOptions: FileOptions(
            cacheControl: '3600',
            upsert: true,
            contentType: contentType,
          ),
        );

    return Supabase.instance.client.storage
        .from(_reportBrandingBucket)
        .getPublicUrl(storagePath);
  }

  Future<XFile?> _pickImage(
    ImageSource source, {
    double? maxWidth,
    int? imageQuality,
  }) async {
    final picker = ImagePicker();
    return picker.pickImage(
      source: source,
      maxWidth: maxWidth,
      imageQuality: imageQuality,
    );
  }

  Future<String> _copyPickedImage(
    XFile pickedFile, {
    required String prefix,
    required bool forceJpg,
  }) async {
    final appDir = await getApplicationDocumentsDirectory();
    final ext = forceJpg ? 'jpg' : _normalizedLogoExtension(pickedFile.path);
    final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final savedImage = await File(
      pickedFile.path,
    ).copy('${appDir.path}/$fileName');
    return savedImage.path;
  }

  Future<String?> syncProfilePhoto(String localPath) async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return null;

      final ext = localPath.contains('.') ? localPath.split('.').last : 'jpg';
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
      final storagePath = '${user.id}/$fileName';

      await client.storage
          .from('avatars')
          .upload(
            storagePath,
            File(localPath),
            fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
          );

      final publicUrl = client.storage
          .from('avatars')
          .getPublicUrl(storagePath);

      await client
          .from('perfis')
          .update({
            'photo_url': publicUrl,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', user.id);

      return publicUrl;
    } catch (e) {
      AppLogger.warning(
        'Erro ao sincronizar foto de perfil',
        tag: 'Settings',
        error: e,
      );
      return null;
    }
  }

  Future<Uint8List?> _httpDownload(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return null;
    final response = await http.get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    return response.bodyBytes;
  }

  String? _localLogoPath(ReportBrandingState branding) {
    final path = (branding.localPath ?? branding.logoPath)?.trim();
    if (path == null || path.isEmpty || path.startsWith('http')) return null;
    return path;
  }

  bool _belongsToAnotherUser(String? storedUserId) {
    final stored = storedUserId?.trim() ?? '';
    if (stored.isEmpty) return false;
    final active = LocalSessionIdentity.resolveUserId().trim();
    return active.isNotEmpty && active != stored;
  }

  /// Prefs da main gravavam o logo sem `user_id`. Com sessão ativa, esse
  /// arquivo não pode ser reaproveitado nem carimbado na conta atual.
  bool _legacyUntrustedForActiveUser(String? storedUserId) {
    final stored = storedUserId?.trim() ?? '';
    if (stored.isNotEmpty) return false;
    final active = LocalSessionIdentity.resolveUserId().trim();
    if (active.isEmpty) return false;
    final path = _prefs.getString(_keyReportLogoPath)?.trim() ?? '';
    final remote = _prefs.getString(_keyReportLogoRemoteUrl)?.trim() ?? '';
    final brand = _prefs.getString(_keyReportBrandName)?.trim() ?? '';
    return path.isNotEmpty || remote.isNotEmpty || brand.isNotEmpty;
  }

  String? _existingLocalFile(String? path) {
    final local = path?.trim();
    if (local == null || local.isEmpty || local.startsWith('http')) return null;
    return File(local).existsSync() ? local : null;
  }

  static String _fileExtension(String path) {
    final name = path.split('/').last;
    if (!name.contains('.')) return '';
    return name.split('.').last.toLowerCase();
  }

  static String _normalizedLogoExtension(String path) {
    final ext = _fileExtension(path);
    if (ext == 'png') return 'png';
    return 'jpg';
  }

  static String _extensionFromUrl(String url) {
    final path = Uri.tryParse(url)?.path ?? url;
    final ext = _fileExtension(path);
    if (ext == 'png') return 'png';
    return 'jpg';
  }

  static const _storageUsage = AppStorageUsage();

  Future<Map<String, String>> getStorageUsage() => _storageUsage.getStorageUsage();

  Future<void> clearCache() => _storageUsage.clearCache();
}
