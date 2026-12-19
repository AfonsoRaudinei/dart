import 'package:intl/intl.dart';

import '../enums/unidade_categoria.dart';

/// Categoria global de produtos da carteira do agrônomo.
///
/// Cada categoria define a unidade de medida e o custo/referência
/// usado para calcular metas de venda por safra.
///
/// Campos legados (valorReal, valorDolar, sacasPorHa) mantidos
/// por retrocompatibilidade de banco — não usar em lógica nova.
/// ADR-022 — SoloForte
class CategoriaGlobal {
  final String id;
  final String userId;
  final String nome;
  final String cor;
  final bool ativo;
  final int ordem;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Código do tipo de produto (coluna `unidade` no SQLite).
  final String unidadeCodigo;

  /// Rótulo de exibição resolvido via [CarteiraTipoProduto].
  final String unidadeLabel;

  /// Indica se [custoSacasHa] se aplica a esta categoria.
  final bool converteSacasHa;

  /// Valor de referência para cálculo de meta.
  final double? valorReferencia;

  // ── Campos legados — mantidos apenas para leitura do banco ─────
  final double? valorReal;
  final double? valorDolar;
  final double? sacasPorHa;

  const CategoriaGlobal({
    required this.id,
    required this.userId,
    required this.nome,
    required this.cor,
    required this.ativo,
    required this.ordem,
    required this.createdAt,
    required this.updatedAt,
    this.unidadeCodigo = UnidadeCategoria.defaultCodigo,
    this.unidadeLabel = UnidadeCategoria.defaultLabel,
    this.converteSacasHa = true,
    this.valorReferencia,
    this.valorReal,
    this.valorDolar,
    this.sacasPorHa,
  });

  factory CategoriaGlobal.fromMap(
    Map<String, Object?> map, {
    String? unidadeLabel,
    bool? converteSacasHa,
  }) {
    final codigo =
        (map['unidade'] as String?) ?? UnidadeCategoria.defaultCodigo;
    return CategoriaGlobal(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      nome: map['nome'] as String,
      cor: map['cor'] as String,
      ativo: (map['ativo'] as int? ?? 1) == 1,
      ordem: map['ordem'] as int? ?? 0,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      unidadeCodigo: codigo,
      unidadeLabel: unidadeLabel ?? UnidadeCategoria.labelForCodigo(codigo),
      converteSacasHa:
          converteSacasHa ?? UnidadeCategoria.converteSacasHaForCodigo(codigo),
      valorReferencia: (map['valor_referencia'] as num?)?.toDouble(),
      valorReal: (map['valor_real'] as num?)?.toDouble(),
      valorDolar: (map['valor_dolar'] as num?)?.toDouble(),
      sacasPorHa: (map['sacas_por_ha'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'nome': nome,
      'cor': cor,
      'ativo': ativo ? 1 : 0,
      'ordem': ordem,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'unidade': unidadeCodigo,
      'valor_referencia': valorReferencia,
      'valor_real': valorReal,
      'valor_dolar': valorDolar,
      'sacas_por_ha': sacasPorHa,
    };
  }

  /// Custo em sacas de grão por hectare.
  double? custoSacasHa(double valorGrao) {
    if (!converteSacasHa) return null;
    if (valorReferencia == null || valorReferencia! <= 0) return null;
    if (valorGrao <= 0) return null;
    return valorReferencia! / valorGrao;
  }

  /// Unidade de um total (meta, realizado, lançamento), sem o "por hectare":
  /// `R$/ha` e `R$ total` viram `R$`; `ton/ha` vira `ton`.
  String get unidadeTotal => unidadeLabel.startsWith(r'R$')
      ? r'R$'
      : unidadeLabel.replaceFirst(RegExp(r'\s*/\s*ha$'), '');

  /// Unidade do valor por hectare: `R$/ha`, `Sacas 60k/ha`, `ton/ha`.
  String get unidadePorHa => '$unidadeTotal/ha';

  /// Quantidade total já formatada com a unidade — ex.: `R$ 200.000`.
  String rotuloTotal(String quantidade) =>
      unidadeTotal == r'R$' ? 'R\$ $quantidade' : '$quantidade $unidadeTotal';

  /// Lê um valor digitado em pt-BR: `1.500,50`, `1.500` ou `1500.5`.
  static double? parseValorBr(String texto) {
    var t = texto.trim();
    if (t.contains(',')) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^[1-9]\d{0,2}(\.\d{3})+$').hasMatch(t)) {
      t = t.replaceAll('.', '');
    }
    return double.tryParse(t);
  }

  /// Texto para editar um número salvo, relido sem erro por [parseValorBr].
  static String textoParaEdicao(double valor) => valor % 1 == 0
      ? valor.toInt().toString()
      : valor.toString().replaceAll('.', ',');

  /// Valor e tipo cadastrados — ex.: `2000 R$/ha`.
  String? rotuloReferencia() {
    final valor = valorReferencia;
    if (valor == null || valor <= 0) return null;
    return '${_formatarValorReferencia(valor)} $unidadeLabel';
  }

  /// Equivalência auxiliar em sacas/ha (Cálculo 8) — ex.: `≈ 15.648 sc/ha`.
  String? rotuloEquivalenteSacasHa(double valorGrao) {
    final sacas = custoSacasHa(valorGrao);
    if (sacas == null) return null;
    return '≈ ${NumberFormat('#,##0.###', 'pt_BR').format(sacas)} sc/ha';
  }

  static String _formatarValorReferencia(double valor) =>
      NumberFormat('#,##0.##', 'pt_BR').format(valor);

  CategoriaGlobal copyWith({
    String? nome,
    String? cor,
    bool? ativo,
    int? ordem,
    String? unidadeCodigo,
    String? unidadeLabel,
    bool? converteSacasHa,
    double? valorReferencia,
  }) {
    return CategoriaGlobal(
      id: id,
      userId: userId,
      nome: nome ?? this.nome,
      cor: cor ?? this.cor,
      ativo: ativo ?? this.ativo,
      ordem: ordem ?? this.ordem,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      unidadeCodigo: unidadeCodigo ?? this.unidadeCodigo,
      unidadeLabel: unidadeLabel ?? this.unidadeLabel,
      converteSacasHa: converteSacasHa ?? this.converteSacasHa,
      valorReferencia: valorReferencia ?? this.valorReferencia,
      valorReal: valorReal,
      valorDolar: valorDolar,
      sacasPorHa: sacasPorHa,
    );
  }
}
