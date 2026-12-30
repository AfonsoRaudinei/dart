/// Faixa do topo dos relatórios (HTML, PDF e capa do PPT).
///
/// Sem [artPath], a faixa é a arte laranja padrão do SoloForte. Com
/// [artPath], é a arte que o emissor enviou em Configurações › Marca dos
/// Relatórios, já cortada na proporção [aspectRatio].
///
/// [logoOnBand] põe o logo do emissor sobre a faixa (à esquerda), no tamanho
/// [logoScale]. Desligado, o logo volta para o timbre, abaixo da faixa.
///
/// O módulo `settings` publica a escolha do usuário em [configure]; os
/// renderers só leem [current]. Não depende de nenhum módulo de domínio.
class ReportHeaderBand {
  const ReportHeaderBand({
    this.artPath,
    this.logoOnBand = true,
    this.logoScale = 1.0,
  });

  /// Arquivo local (JPEG) da arte do emissor. Nulo = faixa padrão.
  final String? artPath;

  /// Mostra o logo do emissor sobre a faixa.
  final bool logoOnBand;

  /// Tamanho do logo sobre a faixa. 1.0 = tamanho original.
  final double logoScale;

  /// Proporção da faixa padrão (1400 × 183 px).
  static const double aspectRatio = 1400 / 183;

  /// Tamanho recomendado para a arte enviada.
  static const int recommendedWidth = 2400;
  static const int recommendedHeight = 314;

  /// Abaixo disso a arte fica sem nitidez no PDF.
  static const int minSharpWidth = 1200;

  /// Faixa permitida para [logoScale].
  static const double minLogoScale = 0.75;
  static const double maxLogoScale = 1.75;

  bool get hasCustomArt => (artPath ?? '').trim().isNotEmpty;

  static ReportHeaderBand _current = const ReportHeaderBand();

  /// Escolha vigente do usuário.
  static ReportHeaderBand get current => _current;

  /// Chamado pelo módulo `settings` quando a marca muda.
  static void configure(ReportHeaderBand band) => _current = band;

  /// Medidas do logo sobre a faixa (fração da faixa), para [scale]. Única
  /// fonte usada pelo HTML/PDF e pela capa do PPT — mantém as duas saídas
  /// iguais. `scale: 1.0` reproduz as medidas originais (sem alterações).
  static ReportBannerLogoGeometry logoGeometry(double scale) {
    final clampedScale = scale.clamp(minLogoScale, maxLogoScale);
    final heightFrac = (0.62 * clampedScale).clamp(0.30, 0.90);
    final maxWidthFrac = (0.30 * clampedScale).clamp(0.15, 0.55);
    return ReportBannerLogoGeometry(
      leftFrac: 0.04,
      topFrac: (1 - heightFrac) / 2,
      heightFrac: heightFrac,
      maxWidthFrac: maxWidthFrac,
      padXFrac: 0.015,
      padYFrac: 0.08,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReportHeaderBand &&
      other.artPath == artPath &&
      other.logoOnBand == logoOnBand &&
      other.logoScale == logoScale;

  @override
  int get hashCode => Object.hash(artPath, logoOnBand, logoScale);
}

/// Posição e tamanho do logo sobre a faixa, em fração da faixa (0–1).
class ReportBannerLogoGeometry {
  const ReportBannerLogoGeometry({
    required this.leftFrac,
    required this.topFrac,
    required this.heightFrac,
    required this.maxWidthFrac,
    required this.padXFrac,
    required this.padYFrac,
  });

  final double leftFrac;
  final double topFrac;
  final double heightFrac;
  final double maxWidthFrac;
  final double padXFrac;
  final double padYFrac;
}
