import 'parametro_comparativo.dart';

/// Foto de uma comparação com a legenda dela.
typedef FotoComparacao = ({String url, String legenda});

class AvaliacaoItem {
  final String id;
  final String titulo;
  final String nomeLadoA;
  final String nomeLadoB;
  final String? nomeLadoC;
  final String? fotoLadoAPath;
  final String? fotoLadoBPath;
  final String? fotoLadoCPath;

  /// Da 4ª foto em diante (ADR-081). As três primeiras ficam em A/B/C, que é
  /// o que versões antigas do app leem.
  final List<FotoComparacao> fotosExtras;
  final String? cultura;
  final List<ParametroComparativo> parametros;
  final String? observacoes;

  /// Foto desta comparação que deve ir no pin. Só o primeiro item que
  /// ainda contém a URL carrega o valor; os demais ficam sem.
  final String? fotoPinUrl;

  /// Data desta comparação. Comparação 1 usa a data do case e fica nula.
  final DateTime? dataComparacao;
  final double? latitude;
  final double? longitude;

  /// Gráfico dos parâmetros: um por parâmetro (escala própria) em vez de um
  /// só com todos. Ausente no JSON = completo.
  final bool graficoIndividual;

  const AvaliacaoItem({
    required this.id,
    required this.titulo,
    this.nomeLadoA = 'Lado A',
    this.nomeLadoB = 'Lado B',
    this.nomeLadoC,
    this.fotoLadoAPath,
    this.fotoLadoBPath,
    this.fotoLadoCPath,
    this.fotosExtras = const [],
    this.cultura,
    this.parametros = const [],
    this.observacoes,
    this.fotoPinUrl,
    this.dataComparacao,
    this.latitude,
    this.longitude,
    this.graficoIndividual = false,
  });

  /// Todas as fotos preenchidas, na ordem do formulário.
  List<FotoComparacao> get fotos => [
    for (final (url, legenda) in [
      (fotoLadoAPath, nomeLadoA),
      (fotoLadoBPath, nomeLadoB),
      (fotoLadoCPath, nomeLadoC ?? ''),
    ])
      if (url != null && url.trim().isNotEmpty)
        (url: url.trim(), legenda: legenda.trim()),
    ...fotosExtras,
  ];

  double get mediaGanhoPercent {
    if (parametros.isEmpty) return 0.0;
    final total = parametros.fold<double>(
      0,
      (sum, item) => sum + item.deltaPercent,
    );
    return total / parametros.length;
  }

  Map<String, dynamic> toJson() {
    final pin = fotoPinUrl?.trim();
    final data = dataComparacao;
    return {
      'id': id,
      'titulo': titulo,
      'nome_lado_a': nomeLadoA,
      'nome_lado_b': nomeLadoB,
      'nome_lado_c': nomeLadoC,
      'foto_lado_a_path': fotoLadoAPath,
      'foto_lado_b_path': fotoLadoBPath,
      'foto_lado_c_path': fotoLadoCPath,
      // Sempre presente: sem a chave, o banco entende que é app antigo e
      // repõe as fotos que já existiam (ADR-081).
      'fotos_extras': [
        for (final foto in fotosExtras)
          {'url': foto.url, 'legenda': foto.legenda},
      ],
      'cultura': cultura,
      'parametros': parametros.map((item) => item.toJson()).toList(),
      'observacoes': observacoes,
      if (pin != null && pin.isNotEmpty) 'foto_pin_url': pin,
      if (data != null) 'data_comparacao': data.toIso8601String(),
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (graficoIndividual) 'grafico_modo': 'individual',
    };
  }

  factory AvaliacaoItem.fromJson(Map<String, dynamic> json) {
    final parametrosRaw = json['parametros'];
    return AvaliacaoItem(
      id: json['id'] as String? ?? '',
      titulo: json['titulo'] as String? ?? '',
      nomeLadoA: _rotulo(json, 'nome_lado_a', 'Lado A'),
      nomeLadoB: _rotulo(json, 'nome_lado_b', 'Lado B'),
      nomeLadoC: _rotuloOpcional(json, 'nome_lado_c'),
      fotoLadoAPath: json['foto_lado_a_path'] as String?,
      fotoLadoBPath: json['foto_lado_b_path'] as String?,
      fotoLadoCPath: json['foto_lado_c_path'] as String?,
      fotosExtras: _fotosExtras(json['fotos_extras']),
      cultura: json['cultura'] as String?,
      parametros: parametrosRaw is List
          ? parametrosRaw
                .whereType<Map>()
                .map(
                  (item) => ParametroComparativo.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList()
          : const [],
      observacoes: json['observacoes'] as String?,
      fotoPinUrl: _urlOpcional(json['foto_pin_url']),
      dataComparacao: _dataOpcional(json['data_comparacao']),
      latitude: _coordOpcional(json['latitude']),
      longitude: _coordOpcional(json['longitude']),
      graficoIndividual: json['grafico_modo'] == 'individual',
    );
  }

  AvaliacaoItem copyWith({
    String? id,
    String? titulo,
    String? nomeLadoA,
    String? nomeLadoB,
    String? nomeLadoC,
    String? fotoLadoAPath,
    String? fotoLadoBPath,
    String? fotoLadoCPath,
    List<FotoComparacao>? fotosExtras,
    String? cultura,
    List<ParametroComparativo>? parametros,
    String? observacoes,
    String? fotoPinUrl,
    DateTime? dataComparacao,
    double? latitude,
    double? longitude,
    bool? graficoIndividual,
    bool clearNomeLadoC = false,
    bool clearFotoLadoA = false,
    bool clearFotoLadoB = false,
    bool clearFotoLadoC = false,
    bool clearCultura = false,
    bool clearObservacoes = false,
    bool clearFotoPinUrl = false,
  }) {
    return AvaliacaoItem(
      id: id ?? this.id,
      titulo: titulo ?? this.titulo,
      nomeLadoA: nomeLadoA ?? this.nomeLadoA,
      nomeLadoB: nomeLadoB ?? this.nomeLadoB,
      nomeLadoC: clearNomeLadoC ? null : nomeLadoC ?? this.nomeLadoC,
      fotoLadoAPath: clearFotoLadoA
          ? null
          : fotoLadoAPath ?? this.fotoLadoAPath,
      fotoLadoBPath: clearFotoLadoB
          ? null
          : fotoLadoBPath ?? this.fotoLadoBPath,
      fotoLadoCPath: clearFotoLadoC
          ? null
          : fotoLadoCPath ?? this.fotoLadoCPath,
      fotosExtras: fotosExtras ?? this.fotosExtras,
      cultura: clearCultura ? null : cultura ?? this.cultura,
      parametros: parametros ?? this.parametros,
      observacoes: clearObservacoes ? null : observacoes ?? this.observacoes,
      fotoPinUrl: clearFotoPinUrl ? null : fotoPinUrl ?? this.fotoPinUrl,
      dataComparacao: dataComparacao ?? this.dataComparacao,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      graficoIndividual: graficoIndividual ?? this.graficoIndividual,
    );
  }

  /// Chave ausente ou valor nulo mantém o fallback legado.
  /// String vazia é rótulo de propósito (slot sem nome) e não vira "Lado B".
  static String _rotulo(
    Map<String, dynamic> json,
    String key,
    String fallback,
  ) {
    if (!json.containsKey(key)) return fallback;
    final raw = json[key];
    if (raw is! String) return fallback;
    return raw.trim();
  }

  /// Item sem URL ou fora do formato é ignorado, sem lançar.
  static List<FotoComparacao> _fotosExtras(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw.whereType<Map>())
        if (_urlOpcional(item['url']) case final url?)
          (
            url: url,
            legenda: item['legenda'] is String
                ? (item['legenda'] as String).trim()
                : '',
          ),
    ];
  }

  static String? _urlOpcional(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _rotuloOpcional(Map<String, dynamic> json, String key) {
    if (!json.containsKey(key)) return null;
    final raw = json[key];
    if (raw is! String) return null;
    return raw.trim();
  }

  /// Chave ausente, nula, vazia ou inválida vira null. Não usa parse sem guarda.
  static DateTime? _dataOpcional(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return DateTime.tryParse(trimmed);
  }

  static double? _coordOpcional(Object? raw) {
    if (raw is num) {
      final value = raw.toDouble();
      return value.isFinite ? value : null;
    }
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final value = double.tryParse(trimmed);
    if (value == null || !value.isFinite) return null;
    return value;
  }
}
