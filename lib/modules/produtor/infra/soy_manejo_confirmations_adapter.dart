import 'package:uuid/uuid.dart';

import '../../../core/contracts/i_soy_manejo_confirmations.dart';
import '../../../core/domain/soy_manejo_confirmation.dart';
import '../../../core/domain/soy_manejo_schedule.dart';
import '../../../core/session/local_session_identity.dart';
import '../data/soy_manejo_confirmation_store.dart';

class SoyManejoConfirmationsAdapter implements ISoyManejoConfirmations {
  SoyManejoConfirmationsAdapter({
    required SoyManejoConfirmationStore store,
    required Future<void> Function() sync,
    String Function()? resolveUserId,
    DateTime Function()? now,
  }) : _store = store,
       _sync = sync,
       _resolveUserId = resolveUserId ?? LocalSessionIdentity.resolveUserId,
       _now = now ?? DateTime.now;

  final SoyManejoConfirmationStore _store;
  final Future<void> Function() _sync;
  final String Function() _resolveUserId;
  final DateTime Function() _now;

  @override
  String get currentUserId => _resolveUserId().trim();

  @override
  Future<SoyManejoConfirmationBook> loadAll() async {
    final userId = currentUserId;
    if (userId.isEmpty) return SoyManejoConfirmationBook.empty();
    return SoyManejoConfirmationBook(await _store.listFor(userId));
  }

  @override
  Future<void> refresh() async {
    try {
      await _sync();
    } catch (_) {
      // O que está no aparelho continua valendo; o sync geral tenta de novo.
    }
  }

  @override
  Future<void> answer({
    required String drawingId,
    required String cycleKey,
    required SoyManejoStageKind stage,
    required bool done,
    String? doneDate,
    String? reason,
  }) async {
    final userId = currentUserId;
    if (userId.isEmpty) {
      throw StateError('Entre na sua conta para confirmar.');
    }
    final date = doneDate?.trim() ?? '';
    if (done && date.isEmpty) {
      throw StateError('Informe a data em que a ação foi feita.');
    }
    final note = reason?.trim() ?? '';
    await _store.insertLocal(
      userId,
      SoyManejoConfirmation(
        id: const Uuid().v4(),
        fieldId: soyManejoFieldId(drawingId),
        cycleKey: cycleKey,
        stage: stage.name,
        done: done,
        doneDate: done ? date : null,
        reason: !done && note.isNotEmpty ? note : null,
        answeredBy: userId,
        answeredByName: '',
        answeredByRole: '',
        answeredAt: _now().toUtc(),
      ),
    );
  }
}
