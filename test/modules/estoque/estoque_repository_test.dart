import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:soloforte_app/core/database/database_migrations_v59.dart';
import 'package:soloforte_app/modules/estoque/data/estoque_repository.dart';
import 'package:soloforte_app/modules/estoque/domain/estoque_direcao.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late EstoqueRepository repo;
  var ids = 0;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 1,
      onCreate: (database, version) =>
          DatabaseMigrationsV59.migrateToV59(database),
    );
    ids = 0;
    repo = EstoqueRepository(
      database: () async => db,
      currentUserId: () => 'produtor-1',
      newId: () => 'id-${ids++}',
      clock: () => DateTime.utc(2026, 11, 30, 12),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('entrada e saída atualizam o saldo', () async {
    await repo.salvarItem(nome: 'Glifosato', tipo: 'Herbicida', unidade: 'L');
    final itemId = (await repo.listarComSaldo()).single.item.id;

    await repo.salvarMovimento(
      itemId: itemId,
      direcao: EstoqueDirecao.entrada,
      quantidade: 10,
      data: DateTime.utc(2026, 11, 1),
    );
    await repo.salvarMovimento(
      itemId: itemId,
      direcao: EstoqueDirecao.saida,
      quantidade: 4,
      data: DateTime.utc(2026, 11, 2),
    );

    final linha = (await repo.listarComSaldo()).single;
    expect(linha.saldo, 6);
    final movimentos = await repo.movimentosDoItem(itemId);
    expect(movimentos.first.direcao, EstoqueDirecao.saida);
  });

  test('saída acima do saldo não grava', () async {
    await repo.salvarItem(nome: 'Ureia', tipo: 'Fertilizante', unidade: 'kg');
    final itemId = (await repo.listarComSaldo()).single.item.id;
    await repo.salvarMovimento(
      itemId: itemId,
      direcao: EstoqueDirecao.entrada,
      quantidade: 5,
      data: DateTime.utc(2026, 11, 1),
    );

    expect(
      () => repo.salvarMovimento(
        itemId: itemId,
        direcao: EstoqueDirecao.saida,
        quantidade: 6,
        data: DateTime.utc(2026, 11, 2),
      ),
      throwsA(isA<EstoqueRegraException>()),
    );
    expect((await repo.listarComSaldo()).single.saldo, 5);
  });

  test('excluir entrada já usada mantém o saldo', () async {
    await repo.salvarItem(nome: 'Ureia', tipo: 'Fertilizante', unidade: 'kg');
    final itemId = (await repo.listarComSaldo()).single.item.id;
    await repo.salvarMovimento(
      itemId: itemId,
      direcao: EstoqueDirecao.entrada,
      quantidade: 10,
      data: DateTime.utc(2026, 11, 1),
    );
    await repo.salvarMovimento(
      itemId: itemId,
      direcao: EstoqueDirecao.saida,
      quantidade: 4,
      data: DateTime.utc(2026, 11, 2),
    );
    final entrada = (await repo.movimentosDoItem(itemId)).last;

    expect(
      () => repo.excluirMovimento(entrada.id),
      throwsA(isA<EstoqueRegraException>()),
    );
    expect((await repo.listarComSaldo()).single.saldo, 6);
  });

  test(
    'quantidade inicial entra no saldo e quantidade inválida não grava',
    () async {
      await repo.salvarItem(
        nome: 'Glifosato',
        tipo: 'Herbicida',
        unidade: 'L',
        valorUnitario: 10,
        quantidadeInicial: 20,
      );
      final linha = (await repo.listarComSaldo()).single;
      expect(linha.saldo, 20);
      final movimentos = await repo.movimentosDoItem(linha.item.id);
      expect(movimentos, hasLength(1));
      expect(movimentos.single.direcao, EstoqueDirecao.entrada);
      expect(movimentos.single.quantidade, 20);
      expect(movimentos.single.valorTotal, 200);

      await repo.salvarItem(
        id: linha.item.id,
        nome: 'Glifosato',
        tipo: 'Herbicida',
        unidade: 'L',
        quantidadeInicial: 99,
      );
      expect((await repo.listarComSaldo()).single.saldo, 20);

      expect(
        () => repo.salvarItem(
          nome: 'Ureia',
          tipo: 'Fertilizante',
          unidade: 'kg',
          quantidadeInicial: 0,
        ),
        throwsA(isA<EstoqueRegraException>()),
      );
      expect(await repo.listarComSaldo(), hasLength(1));
    },
  );

  test('item excluído sai da lista', () async {
    await repo.salvarItem(nome: 'Ureia', tipo: 'Fertilizante', unidade: 'kg');
    final itemId = (await repo.listarComSaldo()).single.item.id;
    await repo.excluirItem(itemId);
    expect(await repo.listarComSaldo(), isEmpty);
  });
}
