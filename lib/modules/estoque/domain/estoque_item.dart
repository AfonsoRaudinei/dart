import 'estoque_datas.dart';

class EstoqueItem {
  const EstoqueItem({
    required this.id,
    required this.userId,
    required this.nome,
    required this.tipo,
    required this.unidade,
    required this.validade,
    required this.indicacao,
    required this.dose,
    required this.valorUnitario,
    required this.observacao,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.syncStatus,
  });

  final String id;
  final String userId;
  final String nome;
  final String tipo;
  final String unidade;
  final DateTime? validade;
  final String? indicacao;
  final String? dose;
  final double? valorUnitario;
  final String? observacao;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String syncStatus;

  factory EstoqueItem.fromMap(Map<String, Object?> map) {
    return EstoqueItem(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      nome: map['nome'] as String,
      tipo: map['tipo'] as String,
      unidade: map['unidade'] as String,
      validade: estoqueDataParse(map['validade'] as String?),
      indicacao: map['indicacao'] as String?,
      dose: map['dose'] as String?,
      valorUnitario: (map['valor_unitario'] as num?)?.toDouble(),
      observacao: map['observacao'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      deletedAt: estoqueDataParse(map['deleted_at'] as String?),
      syncStatus: map['sync_status'] as String,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'nome': nome,
      'tipo': tipo,
      'unidade': unidade,
      'validade': validade == null ? null : estoqueDataIso(validade!),
      'indicacao': indicacao,
      'dose': dose,
      'valor_unitario': valorUnitario,
      'observacao': observacao,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
      'sync_status': syncStatus,
    };
  }
}
