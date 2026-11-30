import 'estoque_datas.dart';
import 'estoque_direcao.dart';

class EstoqueMovimento {
  const EstoqueMovimento({
    required this.id,
    required this.userId,
    required this.itemId,
    required this.direcao,
    required this.quantidade,
    required this.data,
    required this.valorTotal,
    required this.observacao,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.syncStatus,
  });

  final String id;
  final String userId;
  final String itemId;
  final EstoqueDirecao direcao;
  final double quantidade;
  final DateTime data;
  final double? valorTotal;
  final String? observacao;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String syncStatus;

  factory EstoqueMovimento.fromMap(Map<String, Object?> map) {
    return EstoqueMovimento(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      itemId: map['item_id'] as String,
      direcao: EstoqueDirecao.fromDb(map['direcao'] as String?),
      quantidade: (map['quantidade'] as num).toDouble(),
      data: DateTime.parse(map['data'] as String),
      valorTotal: (map['valor_total'] as num?)?.toDouble(),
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
      'item_id': itemId,
      'direcao': direcao.dbValue,
      'quantidade': quantidade,
      'data': estoqueDataIso(data),
      'valor_total': valorTotal,
      'observacao': observacao,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
      'sync_status': syncStatus,
    };
  }
}
