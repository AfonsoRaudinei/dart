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

/// Resultado do envio da arte da faixa: arquivo cortado, original guardado
/// para reajustar o corte, erro para a tela ou aviso de nitidez.
class ReportBannerPickResult {
  final String? path;
  final String? sourcePath;
  final String? error;
  final String? warning;

  const ReportBannerPickResult({
    this.path,
    this.sourcePath,
    this.error,
    this.warning,
  });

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

  /// Arte da faixa do topo, já cortada (JPEG local). Nulo = faixa padrão.
  final String? bannerPath;

  /// Imagem original da faixa, para reajustar o corte sem perder qualidade.
  final String? bannerSourcePath;

  /// Posição vertical do corte na imagem original (0 = topo, 1 = base).
  final double bannerFocusY;

  /// Mostra o logo do emissor sobre a faixa.
  final bool logoOnBanner;

  /// Tamanho do logo sobre a faixa. 1.0 = tamanho original.
  final double logoScale;

  /// Arte do rodapé, já cortada (JPEG local). Nulo = rodapé branco padrão
  /// (logo dourado + "Baixe o SoloForte").
  final String? footerBannerPath;

  /// Imagem original do rodapé, para reajustar o corte sem perder qualidade.
  final String? footerBannerSourcePath;

  /// Posição vertical do corte na imagem original (0 = topo, 1 = base).
  final double footerBannerFocusY;

  const ReportBrandingState({
    this.brandName,
    this.logoPath,
    this.userId,
    this.localPath,
    this.uploadedAt,
    this.remoteUrl,
    this.syncStatus,
    this.bannerPath,
    this.bannerSourcePath,
    this.bannerFocusY = 0.5,
    this.logoOnBanner = true,
    this.logoScale = 1.0,
    this.footerBannerPath,
    this.footerBannerSourcePath,
    this.footerBannerFocusY = 0.5,
  });

  bool get hasCustomBrandName => (brandName ?? '').trim().isNotEmpty;
  bool get hasCustomLogo => (logoPath ?? '').trim().isNotEmpty;
  bool get hasCustomBanner => (bannerPath ?? '').trim().isNotEmpty;
  bool get hasCustomFooterBanner => (footerBannerPath ?? '').trim().isNotEmpty;
  bool get isCustomized =>
      hasCustomBrandName ||
      hasCustomLogo ||
      hasCustomBanner ||
      !logoOnBanner ||
      logoScale != 1.0 ||
      hasCustomFooterBanner;

  ReportBrandingState copyWith({
    String? brandName,
    String? logoPath,
    String? userId,
    String? localPath,
    DateTime? uploadedAt,
    String? remoteUrl,
    String? syncStatus,
    String? bannerPath,
    String? bannerSourcePath,
    double? bannerFocusY,
    bool? logoOnBanner,
    double? logoScale,
    String? footerBannerPath,
    String? footerBannerSourcePath,
    double? footerBannerFocusY,
    bool clearLogo = false,
    bool clearBanner = false,
    bool clearFooterBanner = false,
  }) {
    final nextBannerPath = clearBanner ? null : (bannerPath ?? this.bannerPath);
    final nextBannerSource = clearBanner
        ? null
        : (bannerSourcePath ?? this.bannerSourcePath);
    final nextFocus = clearBanner ? 0.5 : (bannerFocusY ?? this.bannerFocusY);
    final nextLogoOnBanner = logoOnBanner ?? this.logoOnBanner;
    final nextLogoScale = logoScale ?? this.logoScale;
    final nextFooterBannerPath = clearFooterBanner
        ? null
        : (footerBannerPath ?? this.footerBannerPath);
    final nextFooterBannerSource = clearFooterBanner
        ? null
        : (footerBannerSourcePath ?? this.footerBannerSourcePath);
    final nextFooterFocus = clearFooterBanner
        ? 0.5
        : (footerBannerFocusY ?? this.footerBannerFocusY);
    if (clearLogo) {
      return ReportBrandingState(
        brandName: brandName ?? this.brandName,
        userId: userId ?? this.userId,
        syncStatus: syncStatus ?? this.syncStatus,
        bannerPath: nextBannerPath,
        bannerSourcePath: nextBannerSource,
        bannerFocusY: nextFocus,
        logoOnBanner: nextLogoOnBanner,
        logoScale: nextLogoScale,
        footerBannerPath: nextFooterBannerPath,
        footerBannerSourcePath: nextFooterBannerSource,
        footerBannerFocusY: nextFooterFocus,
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
      bannerPath: nextBannerPath,
      bannerSourcePath: nextBannerSource,
      bannerFocusY: nextFocus,
      logoOnBanner: nextLogoOnBanner,
      logoScale: nextLogoScale,
      footerBannerPath: nextFooterBannerPath,
      footerBannerSourcePath: nextFooterBannerSource,
      footerBannerFocusY: nextFooterFocus,
    );
  }
}
