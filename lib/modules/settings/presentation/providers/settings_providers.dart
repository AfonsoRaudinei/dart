import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soloforte_app/core/html_templates/report_footer_band.dart';
import 'package:soloforte_app/core/html_templates/report_header_band.dart';
import '../../data/report_footer_banner_repository.dart';
import '../../data/report_logo_relocate.dart';
import '../../data/settings_repository.dart';
import '../../domain/settings_models.dart';
import 'user_profile_provider.dart';

// --- Repository Provider ---
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  throw UnimplementedError(
    'settingsRepositoryProvider must be overridden in main.dart',
  );
});

// --- Profile Provider ---
class ProfileNotifier extends StateNotifier<ProfileState> {
  final SettingsRepository _repository;
  final Ref _ref;

  ProfileNotifier(this._repository, this._ref) : super(const ProfileState()) {
    _load();
  }

  void _load() {
    state = _repository.loadProfile();
  }

  Future<void> updateImage(ImageSource source) async {
    final newPath = await _repository.pickAndSaveImage(source);
    if (newPath != null) {
      final newState = state.copyWith(imagePath: newPath);
      state = newState;
      await _repository.saveProfile(newState);
      final publicUrl = await _repository.syncProfilePhoto(newPath);
      if (publicUrl != null && publicUrl.trim().isNotEmpty) {
        final userProfile = await _ref.read(currentUserProfileProvider.future);
        if (userProfile != null && userProfile.photoUrl != publicUrl) {
          await _ref
              .read(userProfileRepositoryProvider)
              .updateProfile(
                updated: userProfile.copyWith(photoUrl: publicUrl),
                changedFields: {'photoUrl': userProfile.photoUrl},
              );
        }
        _ref.invalidate(currentUserProfileProvider);
        _ref.invalidate(profileAuditTrailProvider);
      }
    }
  }
}

final profileProvider = StateNotifierProvider<ProfileNotifier, ProfileState>((
  ref,
) {
  final repo = ref.watch(settingsRepositoryProvider);
  return ProfileNotifier(repo, ref);
});

class ReportBrandingNotifier extends StateNotifier<ReportBrandingState> {
  final SettingsRepository _repository;

  ReportBrandingNotifier(this._repository)
    : super(const ReportBrandingState()) {
    // Os renderers (core) leem as faixas (topo e rodapé) por aqui.
    addListener(_publishHeaderBand);
    addListener(_publishFooterBand);
    _load();
    refreshRemote();
  }

  static void _publishHeaderBand(ReportBrandingState branding) {
    final path = branding.bannerPath?.trim();
    ReportHeaderBand.configure(
      ReportHeaderBand(
        artPath: (path != null && path.isNotEmpty) ? path : null,
        logoOnBand: branding.logoOnBanner,
        logoScale: branding.logoScale,
      ),
    );
  }

  static void _publishFooterBand(ReportBrandingState branding) {
    final path = branding.footerBannerPath?.trim();
    ReportFooterBand.configure(
      ReportFooterBand(artPath: (path != null && path.isNotEmpty) ? path : null),
    );
  }

  void _load() {
    state = _repository.loadReportBranding();
  }

  void reloadLocal() {
    _load();
  }

  Future<void> updateBrandName(String? value) async {
    final normalized = value?.trim();
    final next = state.copyWith(
      brandName: normalized != null && normalized.isNotEmpty ? normalized : '',
      syncStatus: 'pending_sync',
    );
    state = next;
    state = await _repository.saveReportBranding(next);
    unawaited(_syncInBackground());
  }

  Future<ReportLogoPickResult> updateLogo(ImageSource source) async {
    final picked = await _repository.pickAndSaveReportLogo(source);
    if (picked.path == null) return picked;
    final next = state.copyWith(
      logoPath: picked.path,
      localPath: picked.path,
      uploadedAt: DateTime.now(),
      syncStatus: 'pending_sync',
    );
    state = next;
    state = await _repository.saveReportBranding(next);
    unawaited(_syncInBackground());
    return picked;
  }

  Future<void> clearLogo() async {
    final next = state.copyWith(clearLogo: true, syncStatus: 'pending_sync');
    state = next;
    state = await _repository.saveReportBranding(next);
    unawaited(_syncInBackground());
  }

  /// Envia a arte da faixa. Devolve erro/aviso para a tela.
  Future<ReportBannerPickResult> updateBanner(ImageSource source) async {
    final picked = await _repository.pickAndSaveReportBanner(source);
    if (picked.path == null) return picked;
    final previous = state;
    state = await _repository.saveReportBranding(
      state.copyWith(
        bannerPath: picked.path,
        bannerSourcePath: picked.sourcePath,
        bannerFocusY: 0.5,
      ),
    );
    await _discardReplaced(previous, keepSource: false);
    unawaited(_syncBannerInBackground());
    return picked;
  }

  /// Refaz o corte a partir do original, na altura [focusY] (0 topo, 1 base).
  Future<ReportBannerPickResult> adjustBannerFocus(double focusY) async {
    final source = state.bannerSourcePath;
    if (!state.hasCustomBanner || source == null) {
      return const ReportBannerPickResult();
    }
    final result = await _repository.createReportBannerFromSource(
      source,
      focusY: focusY,
    );
    if (result.path == null) return result;
    final previous = state;
    state = await _repository.saveReportBranding(
      state.copyWith(bannerPath: result.path, bannerFocusY: focusY),
    );
    await _discardReplaced(previous, keepSource: true);
    unawaited(_syncBannerInBackground());
    return result;
  }

  /// Volta à faixa laranja padrão.
  Future<void> clearBanner() async {
    final previous = state;
    state = await _repository.saveReportBranding(
      state.copyWith(clearBanner: true),
    );
    await _discardReplaced(previous, keepSource: false);
    unawaited(_syncBannerInBackground());
  }

  Future<void> setLogoOnBanner(bool value) async {
    state = await _repository.saveReportBranding(
      state.copyWith(logoOnBanner: value),
    );
  }

  Future<void> setLogoScale(double value) async {
    final clamped = value.clamp(
      ReportHeaderBand.minLogoScale,
      ReportHeaderBand.maxLogoScale,
    );
    state = await _repository.saveReportBranding(
      state.copyWith(logoScale: clamped),
    );
  }

  Future<void> _discardReplaced(
    ReportBrandingState previous, {
    required bool keepSource,
  }) async {
    if (previous.bannerPath != state.bannerPath) {
      await _repository.discardLocalFile(previous.bannerPath);
    }
    final oldSource = previous.bannerSourcePath;
    if (!keepSource &&
        oldSource != state.bannerSourcePath &&
        oldSource != previous.bannerPath) {
      await _repository.discardLocalFile(oldSource);
    }
  }

  /// Envia a arte do rodapé. Devolve erro/aviso para a tela.
  Future<ReportBannerPickResult> updateFooterBanner(ImageSource source) async {
    final picked = await _repository.footerBanner.pickAndSave(source);
    if (picked.path == null) return picked;
    final previous = state;
    state = await _repository.saveReportBranding(
      state.copyWith(
        footerBannerPath: picked.path,
        footerBannerSourcePath: picked.sourcePath,
        footerBannerFocusY: 0.5,
      ),
    );
    await _discardReplacedFooter(previous, keepSource: false);
    unawaited(_syncFooterBannerInBackground());
    return picked;
  }

  /// Refaz o corte do rodapé a partir do original, na altura [focusY].
  Future<ReportBannerPickResult> adjustFooterBannerFocus(
    double focusY,
  ) async {
    final source = state.footerBannerSourcePath;
    if (!state.hasCustomFooterBanner || source == null) {
      return const ReportBannerPickResult();
    }
    final result = await _repository.footerBanner.createFromSource(
      source,
      focusY: focusY,
    );
    if (result.path == null) return result;
    final previous = state;
    state = await _repository.saveReportBranding(
      state.copyWith(
        footerBannerPath: result.path,
        footerBannerFocusY: focusY,
      ),
    );
    await _discardReplacedFooter(previous, keepSource: true);
    unawaited(_syncFooterBannerInBackground());
    return result;
  }

  /// Volta ao rodapé branco padrão (logo dourado + "Baixe o SoloForte").
  Future<void> clearFooterBanner() async {
    final previous = state;
    state = await _repository.saveReportBranding(
      state.copyWith(clearFooterBanner: true),
    );
    await _discardReplacedFooter(previous, keepSource: false);
    unawaited(_syncFooterBannerInBackground());
  }

  Future<void> _discardReplacedFooter(
    ReportBrandingState previous, {
    required bool keepSource,
  }) async {
    if (previous.footerBannerPath != state.footerBannerPath) {
      await _repository.discardLocalFile(previous.footerBannerPath);
    }
    final oldSource = previous.footerBannerSourcePath;
    if (!keepSource &&
        oldSource != state.footerBannerSourcePath &&
        oldSource != previous.footerBannerPath) {
      await _repository.discardLocalFile(oldSource);
    }
  }

  Future<void> _syncFooterBannerInBackground() async {
    await _repository.footerBanner.markPendingSync();
    await _repository.footerBanner.syncRemote(
      ReportFooterBannerData(
        path: state.footerBannerPath,
        sourcePath: state.footerBannerSourcePath,
        focusY: state.footerBannerFocusY,
      ),
    );
  }

  Future<void> reset() async {
    final previous = state;
    state = const ReportBrandingState(syncStatus: 'pending_sync');
    state = await _repository.saveReportBranding(state);
    await _discardReplaced(previous, keepSource: false);
    await _discardReplacedFooter(previous, keepSource: false);
    unawaited(_syncInBackground());
    if (previous.hasCustomBanner) unawaited(_syncBannerInBackground());
    if (previous.hasCustomFooterBanner) {
      unawaited(_syncFooterBannerInBackground());
    }
  }

  Future<void> refreshRemote() async {
    _load();
    state = await relocateReportLogoFiles(_repository);
    final restored = await _repository.restoreLocalLogoIfNeeded();
    state = restored;
    final remote = await _repository.loadRemoteReportBranding();
    if (remote != null) state = remote;
    state = await _repository.relocateReportBannerFiles();
    if (_repository.loadReportBannerSyncStatus() == 'pending_sync') {
      await _repository.syncReportBannerRemote(state);
    } else {
      state = await _repository.restoreReportBannerIfNeeded();
    }
    state = await _repository.relocateReportFooterBannerFiles();
    if (_repository.footerBanner.syncStatus() == 'pending_sync') {
      await _repository.footerBanner.syncRemote(
        ReportFooterBannerData(
          path: state.footerBannerPath,
          sourcePath: state.footerBannerSourcePath,
          focusY: state.footerBannerFocusY,
        ),
      );
    } else {
      state = await _repository.restoreReportFooterBannerIfNeeded();
    }
  }

  Future<void> _syncBannerInBackground() async {
    await _repository.markReportBannerPendingSync();
    await _repository.syncReportBannerRemote(state);
  }

  Future<void> _syncInBackground() async {
    state = await _repository.syncReportBrandingRemote(state);
  }
}

final reportBrandingProvider =
    StateNotifierProvider<ReportBrandingNotifier, ReportBrandingState>((ref) {
      final repo = ref.watch(settingsRepositoryProvider);
      return ReportBrandingNotifier(repo);
    });

// --- Theme Provider ---
class ThemeNotifier extends StateNotifier<String> {
  // 'green', 'blue', 'black'
  final SettingsRepository _repository;

  ThemeNotifier(this._repository) : super('green') {
    state = _repository.loadTheme();
  }

  Future<void> setTheme(String theme) async {
    state = theme;
    await _repository.saveTheme(theme);
  }
}

final themeProvider = StateNotifierProvider<ThemeNotifier, String>((ref) {
  final repo = ref.watch(settingsRepositoryProvider);
  return ThemeNotifier(repo);
});

// --- Storage Provider ---
final storageUsageProvider = FutureProvider.autoDispose<Map<String, String>>((
  ref,
) async {
  final repo = ref.watch(settingsRepositoryProvider);
  return repo.getStorageUsage();
});
