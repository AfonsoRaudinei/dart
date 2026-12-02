import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/services/sync_status_contract.dart';
import '../../../core/session/local_session_identity.dart';
import '../domain/estoque_datas.dart';
import '../domain/estoque_direcao.dart';
import '../domain/estoque_item.dart';
import '../domain/estoque_movimento.dart';
import '../domain/estoque_saldo.dart';

class EstoqueItemComSaldo {
  const EstoqueItemComSaldo({required this.item, required this.saldo});

  final EstoqueItem item;
  final double saldo;
}

class EstoqueRepository {
  EstoqueRepository({
    DatabaseHelper? dbHelper,
    Future<Database> Function()? database,
    String? Function()? currentUserId,
    String Function()? newId,
    DateTime Function()? clock,
  }) : _dbHelper = dbHelper ?? DatabaseHelper.instance,
       _database = database,
       _currentUserId = currentUserId,
       _newId = newId ?? const Uuid().v4,
       _clock = clock ?? DateTime.now;

  final DatabaseHelper _dbHelper;
  final Future<Database> Function()? _database;
  final String? Function()? _currentUserId;
  final String Function() _newId;
  final DateTime Function() _clock;

  Future<Database> _db() {
    final open = _database;
    if (open != null) return open();
    return _dbHelper.database;
  }

  String _userId() {
    final resolve = _currentUserId;
    final raw = resolve == null
        ? LocalSessionIdentity.resolveUserId()
        : (resolve() ?? '');
    final userId = raw.trim();
    if (userId.isEmpty) {
      throw EstoqueRegraException('Entre na sua conta para continuar.');
    }
    return userId;
  }

  Future<List<EstoqueItemComSaldo>> listarComSaldo() async {
    final userId = _userId();
    final db = await _db();
    final itens = await _itensAtivos(db, userId);
    final movimentos = await _movimentosAtivos(db, userId);
    return [
      for (final item in itens)
        EstoqueItemComSaldo(
          item: item,
          saldo: EstoqueSaldo.calcular(
            movimentos.where((movimento) => movimento.itemId == item.id),
          ),
        ),
    ];
  }

  Future<void> salvarItem({
    String? id,
    required String nome,
    required String tipo,
    required String unidade,
    DateTime? validade,
    String? indicacao,
    String? dose,
    double? valorUnitario,
    String? observacao,
    double? quantidadeInicial,
  }) async {
    final userId = _userId();
    final nomeLimpo = nome.trim();
    final tipoLimpo = tipo.trim();
    final unidadeLimpa = unidade.trim();
    if (nomeLimpo.isEmpty) {
      throw EstoqueRegraException('Digite o nome do produto.');
    }
    if (tipoLimpo.isEmpty) {
      throw EstoqueRegraException('Escolha ou digite a categoria do produto.');
    }
    if (unidadeLimpa.isEmpty) {
      throw EstoqueRegraException('Escolha ou digite a unidade.');
    }
    if (valorUnitario != null && (valorUnitario.isNaN || valorUnitario < 0)) {
      throw EstoqueRegraException('Digite um valor unitário de zero ou mais.');
    }

    final db = await _db();
    final now = _clock();
    final atual = id == null ? null : await _itemDoUsuario(db, userId, id);
    if (id != null && atual == null) {
      throw EstoqueRegraException(
        'Não encontramos este insumo. Volte e tente de novo.',
      );
    }

    // Edição não relança saldo. A quantidade inicial só existe no produto novo.
    final entradaInicial = atual == null ? quantidadeInicial : null;
    if (entradaInicial != null) {
      EstoqueSaldo.exigirQuantidade(entradaInicial);
    }

    final item = EstoqueItem(
      id: atual?.id ?? _newId(),
      userId: userId,
      nome: nomeLimpo,
      tipo: tipoLimpo,
      unidade: unidadeLimpa,
      validade: validade,
      indicacao: _vazioParaNulo(indicacao),
      dose: _vazioParaNulo(dose),
      valorUnitario: valorUnitario,
      observacao: _vazioParaNulo(observacao),
      createdAt: atual?.createdAt ?? now,
      updatedAt: now,
      deletedAt: null,
      syncStatus: SyncStatusContract.pendingSync,
    );
    if (entradaInicial == null) {
      await db.insert(
        'estoque_itens',
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }

    final movimento = EstoqueMovimento(
      id: _newId(),
      userId: userId,
      itemId: item.id,
      direcao: EstoqueDirecao.entrada,
      quantidade: entradaInicial,
      data: DateTime(now.year, now.month, now.day),
      valorTotal: EstoqueSaldo.valorTotal(
        valorUnitario: item.valorUnitario,
        quantidade: entradaInicial,
      ),
      observacao: null,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
      syncStatus: SyncStatusContract.pendingSync,
    );
    await db.transaction((txn) async {
      await txn.insert(
        'estoque_itens',
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        'estoque_movimentos',
        movimento.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> salvarMovimento({
    String? id,
    required String itemId,
    required EstoqueDirecao direcao,
    required double quantidade,
    required DateTime data,
    String? observacao,
  }) async {
    final userId = _userId();
    EstoqueSaldo.exigirQuantidade(quantidade);
    final db = await _db();
    final item = await _itemDoUsuario(db, userId, itemId);
    if (item == null || item.deletedAt != null) {
      throw EstoqueRegraException(
        'Não encontramos este insumo. Volte e tente de novo.',
      );
    }

    final ativos = await _movimentosDoItem(db, userId, itemId);
    EstoqueMovimento? atual;
    if (id != null) {
      for (final movimento in ativos) {
        if (movimento.id == id) {
          atual = movimento;
          break;
        }
      }
    }
    if (id != null && atual == null) {
      throw EstoqueRegraException('Movimento não encontrado.');
    }

    final saldoSemEste = EstoqueSaldo.calcular(
      ativos.where((movimento) => movimento.id != id),
    );
    if (direcao == EstoqueDirecao.saida) {
      EstoqueSaldo.exigirSaida(saldo: saldoSemEste, quantidade: quantidade);
    }

    final now = _clock();
    final quantidadeMudou =
        atual == null ||
        (atual.quantidade - quantidade).abs() > EstoqueSaldo.epsilon;
    final movimento = EstoqueMovimento(
      id: atual?.id ?? _newId(),
      userId: userId,
      itemId: itemId,
      direcao: direcao,
      quantidade: quantidade,
      data: data,
      valorTotal: quantidadeMudou
          ? EstoqueSaldo.valorTotal(
              valorUnitario: item.valorUnitario,
              quantidade: quantidade,
            )
          : atual.valorTotal,
      observacao: _vazioParaNulo(observacao),
      createdAt: atual?.createdAt ?? now,
      updatedAt: now,
      deletedAt: null,
      syncStatus: SyncStatusContract.pendingSync,
    );
    await db.insert(
      'estoque_movimentos',
      movimento.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> excluirItem(String id) async {
    final userId = _userId();
    final db = await _db();
    final item = await _itemDoUsuario(db, userId, id);
    if (item == null || item.deletedAt != null) {
      throw EstoqueRegraException(
        'Não encontramos este insumo. Volte e tente de novo.',
      );
    }
    await _marcarExcluido(db, table: 'estoque_itens', id: id, userId: userId);
  }

  Future<void> excluirMovimento(String id) async {
    final userId = _userId();
    final db = await _db();
    final rows = await db.query(
      'estoque_movimentos',
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: [id, userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw EstoqueRegraException('Movimento não encontrado.');
    }
    final movimento = EstoqueMovimento.fromMap(rows.first);
    if (movimento.direcao == EstoqueDirecao.entrada) {
      final ativos = await _movimentosDoItem(db, userId, movimento.itemId);
      final saldoSemEste = EstoqueSaldo.calcular(
        ativos.where((outro) => outro.id != movimento.id),
      );
      if (saldoSemEste < -EstoqueSaldo.epsilon) {
        throw EstoqueRegraException(
          'Esta entrada já foi usada. O saldo ficaria negativo.',
        );
      }
    }
    await _marcarExcluido(
      db,
      table: 'estoque_movimentos',
      id: id,
      userId: userId,
    );
  }

  Future<List<EstoqueMovimento>> movimentosDoItem(String itemId) async {
    final userId = _userId();
    final db = await _db();
    return _movimentosDoItem(db, userId, itemId);
  }

  Future<void> _marcarExcluido(
    Database db, {
    required String table,
    required String id,
    required String userId,
  }) {
    final now = _clock().toIso8601String();
    return db.update(
      table,
      {
        'deleted_at': now,
        'updated_at': now,
        'sync_status': SyncStatusContract.pendingSync,
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<EstoqueItem>> _itensAtivos(Database db, String userId) async {
    final rows = await db.query(
      'estoque_itens',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: [userId],
      orderBy: 'nome COLLATE NOCASE',
    );
    return rows.map(EstoqueItem.fromMap).toList();
  }

  Future<List<EstoqueMovimento>> _movimentosAtivos(
    Database db,
    String userId,
  ) async {
    final rows = await db.query(
      'estoque_movimentos',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: [userId],
    );
    return rows.map(EstoqueMovimento.fromMap).toList();
  }

  Future<List<EstoqueMovimento>> _movimentosDoItem(
    Database db,
    String userId,
    String itemId,
  ) async {
    final rows = await db.query(
      'estoque_movimentos',
      where: 'user_id = ? AND item_id = ? AND deleted_at IS NULL',
      whereArgs: [userId, itemId],
      orderBy: 'data DESC, created_at DESC',
    );
    return rows.map(EstoqueMovimento.fromMap).toList();
  }

  Future<EstoqueItem?> _itemDoUsuario(
    Database db,
    String userId,
    String id,
  ) async {
    final rows = await db.query(
      'estoque_itens',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return EstoqueItem.fromMap(rows.first);
  }

  String? _vazioParaNulo(String? value) {
    final limpo = value?.trim() ?? '';
    return limpo.isEmpty ? null : limpo;
  }
}

String estoqueRotuloSaldo(double saldo, String unidade) {
  final formato = saldo == saldo.roundToDouble() ? '#,##0' : '#,##0.00';
  final texto = NumberFormat(formato, 'pt_BR').format(saldo);
  return '$texto $unidade';
}

String? estoqueValidadeIso(DateTime? validade) =>
    validade == null ? null : estoqueDataIso(validade);
