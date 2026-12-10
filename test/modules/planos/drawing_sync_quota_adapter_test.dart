import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/infra/drawing_sync_quota_adapter.dart';

void main() {
  test('cloudTalhaoLimit delega a UserPlan.limiteTalhoesSincronizados', () {
    final plan = UserPlan(
      id: 'p-prata',
      userId: 'u1',
      plano: PlanoTipo.prata,
      origem: PlanoOrigem.pagamento,
      ativo: true,
      iniciouEm: DateTime(2026),
      expiraEm: DateTime.now().add(const Duration(days: 90)),
      criadoEm: DateTime(2026),
    );
    final adapter = DrawingSyncQuotaAdapter(plan);
    expect(adapter.cloudTalhaoLimit, 500);
  });

  test('pending fail-closed em 0', () {
    expect(DrawingSyncQuotaAdapter.pending().cloudTalhaoLimit, 0);
  });

  test('fromProviders usa planoAtivo enquanto admin carrega', () {
    final ouro = UserPlan(
      id: 'p-ouro',
      userId: 'u1',
      plano: PlanoTipo.ouro,
      origem: PlanoOrigem.pagamento,
      ativo: true,
      iniciouEm: DateTime(2026),
      expiraEm: DateTime.now().add(const Duration(days: 365)),
      criadoEm: DateTime(2026),
    );

    final quota = DrawingSyncQuotaAdapter.fromProviders(
      planWithAdmin: null,
      planoAtivo: ouro,
      user: null,
    );
    expect(quota.cloudTalhaoLimit, isNull);
  });

  test('resolveEffectivePlan prefere planWithAdmin', () {
    final prata = UserPlan(
      id: 'p-prata',
      userId: 'u1',
      plano: PlanoTipo.prata,
      origem: PlanoOrigem.pagamento,
      ativo: true,
      iniciouEm: DateTime(2026),
      expiraEm: DateTime.now().add(const Duration(days: 90)),
      criadoEm: DateTime(2026),
    );
    final ouro = prata.copyWith(id: 'p-ouro', plano: PlanoTipo.ouro);

    final resolved = DrawingSyncQuotaAdapter.resolveEffectivePlan(
      planWithAdmin: prata,
      planoAtivo: ouro,
      user: null,
    );
    expect(resolved?.plano, PlanoTipo.prata);
  });

  test('resolveEffectivePlan carimba admin via JWT', () {
    final plan = UserPlan(
      id: 'p-bronze',
      userId: 'u1',
      plano: PlanoTipo.bronze,
      origem: PlanoOrigem.pagamento,
      ativo: true,
      iniciouEm: DateTime(2026),
      expiraEm: DateTime.now().add(const Duration(days: 30)),
      criadoEm: DateTime(2026),
    );
    final adminUser = User(
      id: 'u1',
      appMetadata: const {'role': 'admin'},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: DateTime.now().toIso8601String(),
    );

    final resolved = DrawingSyncQuotaAdapter.resolveEffectivePlan(
      planWithAdmin: null,
      planoAtivo: plan,
      user: adminUser,
    );
    expect(resolved?.isAdmin, isTrue);
    expect(resolved?.limiteTalhoesSincronizados, isNull);
  });
}