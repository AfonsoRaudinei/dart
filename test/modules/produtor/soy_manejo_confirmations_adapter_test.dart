import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/database/database_migrations_v60.dart';
import 'package:soloforte_app/core/domain/soy_manejo_schedule.dart';
import 'package:soloforte_app/core/services/sync_status_contract.dart';
import 'package:soloforte_app/modules/produtor/data/soy_manejo_confirmation_store.dart';
import 'package:soloforte_app/modules/produtor/infra/soy_manejo_confirmations_adapter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Database db;
  late SoyManejoConfirmationStore store;
  var userId = 'produtor';
  var clock = DateTime.utc(2026, 12, 5, 10);

  setUp(() async {
    userId = 'produtor';
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await DatabaseMigrationsV60.migrateToV60(db);
    store = SoyManejoConfirmationStore(() async => db);
  });

  tearDown(() => db.close());

  SoyManejoConfirmationsAdapter adapter({Future<void> Function()? sync}) {
    return SoyManejoConfirmationsAdapter(
      store: store,
      sync: sync ?? () async {},
      resolveUserId: () => userId,
      now: () => clock = clock.add(const Duration(minutes: 1)),
    );
  }

  Future<void> answer({required bool done, String? date, String? reason}) {
    return adapter().answer(
      drawingId: 'vinc_talhao-1',
      cycleKey: 'safra:2026/2027',
      stage: SoyManejoStageKind.fungicida1,
      done: done,
      doneDate: date,
      reason: reason,
    );
  }

  test('sem rede a resposta fica no aparelho, pendente de envio', () async {
    await answer(done: true, date: '2026-12-02');
    await adapter(sync: () async => throw Exception('sem rede')).refresh();

    final pending = await store.pending('produtor');
    expect(pending.single.fieldId, 'talhao-1');
    expect(pending.single.doneDate, '2026-12-02');
    expect(pending.single.reason, isNull);
  });

  test('corrigir acrescenta e não apaga a resposta anterior', () async {
    await answer(done: true, date: '2026-12-02');
    await answer(done: false, reason: ' Choveu ');

    final book = await adapter().loadAll();
    final history = book.history(
      drawingId: 'talhao-1',
      cycleKey: 'safra:2026/2027',
      stage: SoyManejoStageKind.fungicida1,
    );

    expect(history.map((item) => item.done), [false, true]);
    expect(history.first.reason, 'Choveu');
    expect(history.first.doneDate, isNull);
  });

  test('feita sem data e sem sessão são recusadas', () async {
    await expectLater(answer(done: true), throwsStateError);
    userId = '';
    await expectLater(answer(done: false), throwsStateError);
    expect(await store.pending('produtor'), isEmpty);
  });

  test('outra conta no mesmo aparelho não lê nem envia a resposta', () async {
    await answer(done: true, date: '2026-12-02');

    userId = 'outra-conta';
    final book = await adapter().loadAll();

    expect(
      book.latest(
        drawingId: 'talhao-1',
        cycleKey: 'safra:2026/2027',
        stage: SoyManejoStageKind.fungicida1,
      ),
      isNull,
    );
    expect(await store.pending('outra-conta'), isEmpty);
  });

  test('resposta do servidor traz o autor e sai da fila', () async {
    await answer(done: true, date: '2026-12-02');
    final local = (await store.pending('produtor')).single;

    await store.upsertRemote(
      'produtor',
      soyManejoConfirmationFromRow({
        'id': local.id,
        'drawing_id': local.fieldId,
        'cycle_key': local.cycleKey,
        'stage': local.stage,
        'done': true,
        'done_date': '2026-12-02',
        'reason': null,
        'answered_by': 'produtor',
        'answered_by_name': 'Jonathan',
        'answered_by_role': 'produtor',
        'answered_at': local.answeredAt.toIso8601String(),
      }),
    );

    expect(await store.pending('produtor'), isEmpty);
    expect((await store.listFor('produtor')).single.answeredByName, 'Jonathan');
  });

  test('falha de envio continua na fila para a próxima tentativa', () async {
    await answer(done: true, date: '2026-12-02');
    final id = (await store.pending('produtor')).single.id;

    await store.markStatus('produtor', id, SyncStatusContract.syncError);

    expect(await store.pending('produtor'), hasLength(1));
  });
}
