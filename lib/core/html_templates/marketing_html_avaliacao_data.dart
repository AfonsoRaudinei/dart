part of 'marketing_html_renderer.dart';

DateTime? _marketingParseIsoDateTime(String? iso) {
  if (iso == null || iso.trim().isEmpty) return null;
  try {
    return DateTime.parse(iso);
  } catch (_) {
    return null;
  }
}

class _MarketingParametroData {
  final String titulo;
  final double testemunha;
  final double teste;
  final String? unidade;

  const _MarketingParametroData({
    required this.titulo,
    required this.testemunha,
    required this.teste,
    this.unidade,
  });

  double get deltaPercent =>
      testemunha != 0 ? ((teste - testemunha) / testemunha) * 100 : 0.0;

  static List<_MarketingParametroData> listFrom(dynamic raw) {
    if (raw == null) return const [];
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) {
            final map = Map<String, dynamic>.from(item);
            return _MarketingParametroData(
              titulo: map['titulo'] as String? ?? '',
              testemunha: _num(map['testemunha']) ?? 0.0,
              teste: _num(map['teste']) ?? 0.0,
              unidade: map['unidade'] as String?,
            );
          })
          .where((item) => item.titulo.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static double? _num(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.replaceAll(',', '.'));
    return null;
  }
}

class _MarketingAvaliacaoData {
  final String titulo;
  final String nomeLadoA;
  final String nomeLadoB;
  final String nomeLadoC;
  final String? fotoLadoAPath;
  final String? fotoLadoBPath;
  final String? fotoLadoCPath;

  /// Da 4ª foto em diante, já com a legenda resolvida (ADR-081).
  final List<(String nome, String url)> fotosExtras;
  final String? cultura;
  final List<_MarketingParametroData> parametros;
  final String? observacoes;
  final DateTime? dataComparacao;
  final double? latitude;
  final double? longitude;
  final bool graficoIndividual;

  const _MarketingAvaliacaoData({
    required this.titulo,
    required this.nomeLadoA,
    required this.nomeLadoB,
    required this.nomeLadoC,
    this.fotoLadoAPath,
    this.fotoLadoBPath,
    this.fotoLadoCPath,
    this.fotosExtras = const [],
    this.cultura,
    this.parametros = const [],
    this.observacoes,
    this.dataComparacao,
    this.latitude,
    this.longitude,
    this.graficoIndividual = false,
  });

  bool get temTexto => observacoes?.trim().isNotEmpty == true;

  bool get temConteudo =>
      parametros.isNotEmpty ||
      fotosExtras.isNotEmpty ||
      [
        fotoLadoAPath,
        fotoLadoBPath,
        fotoLadoCPath,
      ].any((foto) => foto?.trim().isNotEmpty == true);

  double get mediaGanhoPercent {
    if (parametros.isEmpty) return 0.0;
    final total = parametros.fold<double>(
      0,
      (sum, item) => sum + item.deltaPercent,
    );
    return total / parametros.length;
  }

  static List<_MarketingAvaliacaoData> listFrom(dynamic raw) {
    if (raw == null) return const [];
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded.whereType<Map>().map((item) {
        final map = Map<String, dynamic>.from(item);
        return _MarketingAvaliacaoData(
          titulo: map['titulo'] as String? ?? '',
          nomeLadoA: _nonEmpty(map['nome_lado_a'] as String?, 'Lado A', 1),
          nomeLadoB: _nonEmpty(map['nome_lado_b'] as String?, 'Lado B', 2),
          nomeLadoC: _nonEmpty(map['nome_lado_c'] as String?, 'Lado C', 3),
          fotoLadoAPath: map['foto_lado_a_path'] as String?,
          fotoLadoBPath: map['foto_lado_b_path'] as String?,
          fotoLadoCPath: map['foto_lado_c_path'] as String?,
          fotosExtras: _extrasFrom(map['fotos_extras']),
          cultura: map['cultura'] as String?,
          parametros: _MarketingParametroData.listFrom(map['parametros']),
          observacoes: map['observacoes'] as String?,
          dataComparacao: _marketingParseIsoDateTime(
            map['data_comparacao'] as String?,
          ),
          latitude: RelatorioHtmlRenderer.readCoordinate(map['latitude']),
          longitude: RelatorioHtmlRenderer.readCoordinate(map['longitude']),
          graficoIndividual: map['grafico_modo'] == 'individual',
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  static List<(String, String)> _extrasFrom(dynamic raw) {
    if (raw is! List) return const [];
    final extras = <(String, String)>[];
    for (final item in raw.whereType<Map>()) {
      final url = item['url'];
      if (url is! String || url.trim().isEmpty) continue;
      final legenda = item['legenda'];
      extras.add((
        _nonEmpty(legenda is String ? legenda : '', '', extras.length + 4),
        url.trim(),
      ));
    }
    return extras;
  }

  /// Nome ausente é case antigo e mantém [legado]. Vazio é foto sem legenda,
  /// que no relatório vira "Foto N".
  static String _nonEmpty(String? value, String legado, int ordem) {
    if (value == null) return legado;
    final trimmed = value.trim();
    return trimmed.isEmpty ? 'Foto $ordem' : trimmed;
  }
}