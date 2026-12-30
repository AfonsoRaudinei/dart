/// Rodapé dos relatórios (HTML, PDF e capa do PPT).
///
/// Sem [artPath], o rodapé é branco, com o logo dourado do SoloForte e o
/// texto "Baixe o SoloForte", linkando para a loja. Com [artPath], é a arte
/// que o emissor enviou em Configurações › Marca dos Relatórios, já cortada
/// na proporção [aspectRatio] — o link para a loja continua.
///
/// O módulo `settings` publica a escolha do usuário em [configure]; os
/// renderers só leem [current]. Não depende de nenhum módulo de domínio.
class ReportFooterBand {
  const ReportFooterBand({this.artPath});

  /// Arquivo local (JPEG) da arte do emissor. Nulo = rodapé branco padrão.
  final String? artPath;

  /// Proporção do rodapé padrão (1076 × 297 px).
  static const double aspectRatio = 1076 / 297;

  /// Tamanho recomendado para a arte enviada.
  static const int recommendedWidth = 1076;
  static const int recommendedHeight = 297;

  /// Abaixo disso a arte fica sem nitidez no PDF.
  static const int minSharpWidth = 800;

  bool get hasCustomArt => (artPath ?? '').trim().isNotEmpty;

  static ReportFooterBand _current = const ReportFooterBand();

  /// Escolha vigente do usuário.
  static ReportFooterBand get current => _current;

  /// Chamado pelo módulo `settings` quando a marca muda.
  static void configure(ReportFooterBand band) => _current = band;

  @override
  bool operator ==(Object other) =>
      other is ReportFooterBand && other.artPath == artPath;

  @override
  int get hashCode => artPath.hashCode;
}
