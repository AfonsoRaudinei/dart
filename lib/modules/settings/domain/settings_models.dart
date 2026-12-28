class ProfileState {
  final String? imagePath;
  final bool useAsAppIcon;

  const ProfileState({this.imagePath, this.useAsAppIcon = false});

  ProfileState copyWith({String? imagePath, bool? useAsAppIcon}) {
    return ProfileState(
      imagePath: imagePath ?? this.imagePath,
      useAsAppIcon: useAsAppIcon ?? this.useAsAppIcon,
    );
  }
}

/// Resultado do pick do logo: path local, erro para a tela, ou aviso de dimensão.
class ReportLogoPickResult {
  final String? path;
  final String? error;
  final String? warning;

  const ReportLogoPickResult({this.path, this.error, this.warning});

  bool get cancelled => path == null && error == null;
}

class ReportBrandingState {
  final String? brandName;
  final String? logoPath;
  final String? userId;
  final String? localPath;
  final DateTime? uploadedAt;
  final String? remoteUrl;
  final String? syncStatus;

  const ReportBrandingState({
    this.brandName,
    this.logoPath,
    this.userId,
    this.localPath,
    this.uploadedAt,
    this.remoteUrl,
    this.syncStatus,
  });

  bool get hasCustomBrandName => (brandName ?? '').trim().isNotEmpty;
  bool get hasCustomLogo => (logoPath ?? '').trim().isNotEmpty;
  bool get isCustomized => hasCustomBrandName || hasCustomLogo;

  ReportBrandingState copyWith({
    String? brandName,
    String? logoPath,
    String? userId,
    String? localPath,
    DateTime? uploadedAt,
    String? remoteUrl,
    String? syncStatus,
    bool clearLogo = false,
  }) {
    if (clearLogo) {
      return ReportBrandingState(
        brandName: brandName ?? this.brandName,
        userId: userId ?? this.userId,
        syncStatus: syncStatus ?? this.syncStatus,
      );
    }
    return ReportBrandingState(
      brandName: brandName ?? this.brandName,
      logoPath: logoPath ?? this.logoPath,
      userId: userId ?? this.userId,
      localPath: localPath ?? this.localPath,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
