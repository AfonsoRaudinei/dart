import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/planos/data/repositories/plano_active_plan_picker.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';

UserPlan _plan({
  required String id,
  required PlanoTipo tipo,
  required DateTime expiraEm,
  bool ativo = true,
}) {
  return UserPlan(
    id: id,
    userId: 'u1',
    plano: tipo,
    origem: PlanoOrigem.pagamento,
    ativo: ativo,
    iniciouEm: DateTime(2026),
    expiraEm: expiraEm,
    criadoEm: DateTime(2026),
  );
}

void main() {
  group('pickActiveUserPlan', () {
    test('ignora expirado e escolhe tier ouro', () {
      final future = DateTime.now().add(const Duration(days: 30));
      final past = DateTime.now().subtract(const Duration(days: 1));

      final picked = pickActiveUserPlan([
        _plan(id: 'bronze', tipo: PlanoTipo.bronze, expiraEm: future),
        _plan(id: 'ouro', tipo: PlanoTipo.ouro, expiraEm: future),
        _plan(id: 'expired', tipo: PlanoTipo.ouro, expiraEm: past),
      ], 'u1');

      expect(picked.id, 'ouro');
    });

    test('mesmo tier: maior expira_em', () {
      final sooner = DateTime.now().add(const Duration(days: 10));
      final later = DateTime.now().add(const Duration(days: 90));

      final picked = pickActiveUserPlan([
        _plan(id: 'prata-a', tipo: PlanoTipo.prata, expiraEm: sooner),
        _plan(id: 'prata-b', tipo: PlanoTipo.prata, expiraEm: later),
      ], 'u1');

      expect(picked.id, 'prata-b');
    });

    test('sem vigente retorna free', () {
      final past = DateTime.now().subtract(const Duration(days: 2));
      final picked = pickActiveUserPlan([
        _plan(id: 'old', tipo: PlanoTipo.ouro, expiraEm: past),
      ], 'u1');

      expect(picked.id, 'free');
      expect(picked.userId, 'u1');
    });
  });
}