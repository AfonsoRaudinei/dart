import '../../../core/contracts/i_teste_execucao_lookup.dart';

/// O que a Avaliação copia de uma [TesteExecucaoOption] já gravada.
class AvaliacaoTestePrefill {
  const AvaliacaoTestePrefill({
    required this.execucaoId,
    required this.drawingId,
    this.talhao,
    this.areaHaText,
    this.fotoUrl,
    this.implementacao,
  });

  final String execucaoId;
  final String drawingId;
  final String? talhao;
  final String? areaHaText;
  final String? fotoUrl;
  final String? implementacao;

  factory AvaliacaoTestePrefill.fromOption(TesteExecucaoOption option) {
    final talhao = _blankToNull(option.talhao);
    final foto = _blankToNull(option.fotoUrl);
    final implementacao = _blankToNull(option.implementacao);
    final area = option.areaHa;
    String? areaHaText;
    if (area != null) {
      areaHaText = area == area.roundToDouble()
          ? area.toStringAsFixed(0)
          : area.toStringAsFixed(2);
    }
    return AvaliacaoTestePrefill(
      execucaoId: option.id,
      drawingId: option.drawingId,
      talhao: talhao,
      areaHaText: areaHaText,
      fotoUrl: foto,
      implementacao: implementacao,
    );
  }
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}
