/// Faixa do topo dos relatórios (HTML, PDF e capa do PPT).
///
/// Sem [artPath], a faixa é a arte laranja padrão do SoloForte. Com
/// [artPath], é a arte que o emissor enviou em Configurações › Marca dos
/// Relatórios, já cortada na proporção [aspectRatio].
///
/// [logoOnBand] põe o logo do emissor num selo branco sobre a faixa (à
/// esquerda). Desligado, o logo volta para o timbre, abaixo da faixa.
///
/// O módulo `settings` publica a escolha do usuário em [configure]; os
/// renderers só leem [current]. Não depende de nenhum módulo de domínio.
class ReportHeaderBand {
  const ReportHeaderBand({this.artPath, this.logoOnBand = true});

  /// Arquivo local (JPEG) da arte do emissor. Nulo = faixa padrão.
  final String? artPath;

  /// Mostra o logo do emissor sobre a faixa.
  final bool logoOnBand;

  /// Proporção da faixa padrão (1400 × 183 px).
  static const double aspectRatio = 1400 / 183;

  /// Tamanho recomendado para a arte enviada.
  static const int recommendedWidth = 2400;
  static const int recommendedHeight = 314;

  /// Abaixo disso a arte fica sem nitidez no PDF.
  static const int minSharpWidth = 1200;

  bool get hasCustomArt => (artPath ?? '').trim().isNotEmpty;

  static ReportHeaderBand _current = const ReportHeaderBand();

  /// Escolha vigente do usuário.
  static ReportHeaderBand get current => _current;

  /// Chamado pelo módulo `settings` quando a marca muda.
  static void configure(ReportHeaderBand band) => _current = band;

  @override
  bool operator ==(Object other) =>
      other is ReportHeaderBand &&
      other.artPath == artPath &&
      other.logoOnBand == logoOnBand;

  @override
  int get hashCode => Object.hash(artPath, logoOnBand);
}
