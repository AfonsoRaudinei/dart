import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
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

  Future<void> toggleUseAsAppIcon(bool value) async {
    final newState = state.copyWith(useAsAppIcon: value);
    state = newState;
    await _repository.saveProfile(newState);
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
    _load();
    refreshRemote();
  }

  void _load() {
    state = _repository.loadReportBranding();
  }

  void reloadLocal() {
    _load();
  }

  /// Só valida e copia a imagem. Ela entra na marca quando o usuário salva.
  Future<ReportLogoPickResult> pickLogo(ImageSource source) {
    return _repository.pickAndSaveReportLogo(source);
  }

  /// Grava o rascunho da tela de uma vez e envia em segundo plano.
  Future<void> save({
    required String brandName,
    String? newLogoPath,
    bool removeLogo = false,
  }) async {
    final current = _repository.loadReportBranding();
    final replaced = newLogoPath != null;
    final removed = removeLogo && !replaced;
    final saved = await _repository.saveReportBranding(
      ReportBrandingState(
        brandName: brandName.trim(),
        logoPath: replaced || removed ? newLogoPath : current.logoPath,
        localPath: replaced || removed ? newLogoPath : current.localPath,
        remoteUrl: removed ? null : current.remoteUrl,
        uploadedAt: replaced
            ? DateTime.now()
            : (removed ? null : current.uploadedAt),
        userId: current.userId,
        syncStatus: 'pending_sync',
      ),
    );
    if (!mounted) return;
    state = saved;
    unawaited(_syncInBackground());
  }

  Future<void> refreshRemote() async {
    _load();
    final restored = await _repository.restoreLocalLogoIfNeeded();
    if (!mounted) return;
    state = restored;
    if (restored.syncStatus == 'pending_sync') {
      unawaited(_syncInBackground());
      return;
    }
    final remote = await _repository.loadRemoteReportBranding();
    if (remote == null || !mounted) return;
    state = remote;
  }

  Future<void> _syncInBackground() async {
    final synced = await _repository.syncReportBrandingRemote();
    if (mounted) state = synced;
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
