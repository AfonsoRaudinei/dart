import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/app/adapters/agenda_ai_recommendation_context_adapter.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/modules/agenda/data/repositories/agenda_repository.dart';
import 'package:soloforte_app/modules/agenda/domain/entities/event.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_lancamento.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_meta.dart';
import 'package:soloforte_app/modules/carteira/data/repositories/carteira_repository_impl.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_safra.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/categoria_global.dart';

class _SemEventos extends Fake implements AgendaRepository {
  @override
  Future<List<Event>> getAllEvents() async => [];
}

class _Clientes extends Fake implements IClientLookup {
  @override
  Future<List<ClientSummary>> listAtivos() async => [
    const ClientSummary(id: 'a', name: 'Ademir', areaTotal: 750, active: true),
    const ClientSummary(id: 'b', name: 'Bruno', areaTotal: 100, active: true),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  const user = 'u';
  final now = DateTime.utc(2026, 9, 10);
  late Database db;
  late CarteiraRepositoryImpl repo;

  setUp(() async {
    LocalSessionIdentity.resetForTesting();
    LocalSessionIdentity.remember(user);
    databaseFactory = databaseFactoryFfi;
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 1,
      singleInstance: false,
      onCreate: (db, _) =>
          DatabaseHelper.instance.runMigrationsForTesting(db, 0, 57),
    );
    repo = CarteiraRepositoryImpl(dbHelper: _InMemoryDbHelper(db));
    for (final (id, area) in [('a', 750.0), ('b', 100.0)]) {
      await db.insert('clients', {
        'id': id,
        'user_id': user,
        'nome': id,
        'area_total': area,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
    }
    await repo.saveSafra(
      CarteiraSafra(
        id: 's',
        userId: user,
        nome: '2026/2027',
        dataInicio: now,
        dataFim: now,
        ativa: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.saveCategoria(
      CategoriaGlobal(
        id: 'c',
        userId: user,
        nome: 'T.A',
        cor: '#4ADE80',
        ativo: true,
        ordem: 0,
        valorReferencia: 18,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.saveMeta(
      CarteiraMeta(
        id: 'm',
        userId: user,
        safraId: 's',
        categoriaId: 'c',
        quantidade: 200000,
        createdAt: now,
        updatedAt: now,
      ),
    );
    // Lançamento antigo, gravado com quantidade = meta × 40%.
    await repo.saveLancamento(
      CarteiraLancamento(
        id: 'l',
        userId: user,
        safraId: 's',
        categoriaId: 'c',
        clienteId: 'a',
        quantidade: 80000,
        closedPercent: 40,
        tipoFechamento: TipoFechamento.vendido,
        dataLancamento: now,
        createdAt: now,
      ),
    );
  });

  tearDown(() => db.close());

  test('lançamento antigo é recalculado pelo potencial sem regravar', () async {
    expect(await repo.getRealizadoBySafraCategoria('s', 'c', user), 5400);
    final rows = await db.query('carteira_lancamentos');
    expect(rows.single['quantidade'], 80000);
  });

  test('assistente IA enxerga os lançamentos', () async {
    final context = await AgendaAiRecommendationContextAdapter(
      carteiraRepository: repo,
      agendaRepository: _SemEventos(),
      clientLookup: _Clientes(),
    ).buildForUser(user);

    expect(context.annualAchievedValue, 5400);
    final porId = {for (final o in context.opportunities) o.clientId: o};
    expect(porId['a']!.categoryProgressPercent, 40);
    expect(porId['a']!.categoryAchievedValue, 5400);
    expect(porId['b']!.categoryProgressPercent, 0);
  });
}

class _InMemoryDbHelper extends Fake implements DatabaseHelper {
  _InMemoryDbHelper(this._db);

  final Database _db;

  @override
  Future<Database> get database async => _db;
}
