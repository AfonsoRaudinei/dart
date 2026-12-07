import 'dart:convert';

/// O que entra na story da foto do Resultado (ADR-075).
///
/// O JSON da coluna `story_linhas_json` guarda só as chaves desligadas.
/// Null, vazio, inválido ou chave ausente = ligado. Só `false` explícito desliga.
class StoryLinhasPublicacao {
  final bool produto;
  final bool ganho;
  final bool dePara;
  final bool retorno;
  final bool marca;

  const StoryLinhasPublicacao({
    this.produto = true,
    this.ganho = true,
    this.dePara = true,
    this.retorno = true,
    this.marca = true,
  });

  static const todas = StoryLinhasPublicacao();

  bool get todasLigadas => produto && ganho && dePara && retorno && marca;

  bool get todasDesligadas =>
      !produto && !ganho && !dePara && !retorno && !marca;

  static StoryLinhasPublicacao parse(Object? raw) {
    final map = _mapOf(raw);
    if (map == null) return todas;
    return StoryLinhasPublicacao(
      produto: map['produto'] != false,
      ganho: map['ganho'] != false,
      dePara: map['de_para'] != false,
      retorno: map['retorno'] != false,
      marca: map['marca'] != false,
    );
  }

  /// Null quando as cinco linhas estão ligadas.
  String? toJsonString() {
    if (todasLigadas) return null;
    final off = <String, bool>{};
    if (!produto) off['produto'] = false;
    if (!ganho) off['ganho'] = false;
    if (!dePara) off['de_para'] = false;
    if (!retorno) off['retorno'] = false;
    if (!marca) off['marca'] = false;
    return jsonEncode(off);
  }

  StoryLinhasPublicacao copyWith({
    bool? produto,
    bool? ganho,
    bool? dePara,
    bool? retorno,
    bool? marca,
  }) {
    return StoryLinhasPublicacao(
      produto: produto ?? this.produto,
      ganho: ganho ?? this.ganho,
      dePara: dePara ?? this.dePara,
      retorno: retorno ?? this.retorno,
      marca: marca ?? this.marca,
    );
  }

  static Map<String, dynamic>? _mapOf(Object? raw) {
    if (raw == null) return null;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is! String) return null;
    final text = raw.trim();
    if (text.isEmpty) return null;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    return other is StoryLinhasPublicacao &&
        other.produto == produto &&
        other.ganho == ganho &&
        other.dePara == dePara &&
        other.retorno == retorno &&
        other.marca == marca;
  }

  @override
  int get hashCode => Object.hash(produto, ganho, dePara, retorno, marca);
}
