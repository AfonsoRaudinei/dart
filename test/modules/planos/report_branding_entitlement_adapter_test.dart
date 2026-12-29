import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/infra/report_branding_entitlement_adapter.dart';

/// ADR-012, Adendo 3: marca própria nos relatórios só no plano pago.
void main() {
  final futureExpiry = DateTime.now().add(const Duration(days: 30));
  final pastExpiry = DateTime.now().subtract(const Duration(days: 1));

  UserPlan plan({
    required PlanoTipo tipo,
    bool ativo = true,
    DateTime? expiraEm,
    bool isAdmin = false,
  }) {
    return UserPlan(
      id: 'p1',
      userId: 'u1',
      plano: tipo,
      origem: PlanoOrigem.pagamento,
      ativo: ativo,
      iniciouEm: DateTime(2026, 1, 1),
      expiraEm: expiraEm ?? futureExpiry,
      criadoEm: DateTime(2026, 1, 1),
      isAdmin: isAdmin,
    );
  }

  test('Bronze, Prata e Ouro ativos liberam a marca própria', () {
    for (final tipo in PlanoTipo.values) {
      expect(
        reportBrandingEnabledForUserPlan(plan(tipo: tipo)),
        isTrue,
        reason: tipo.name,
      );
    }
  });

  test('plano gratuito não libera', () {
    expect(
      reportBrandingEnabledForUserPlan(UserPlan.free(userId: 'u1')),
      isFalse,
    );
  });

  test('plano vencido ou inativo não libera', () {
    expect(
      reportBrandingEnabledForUserPlan(
        plan(tipo: PlanoTipo.ouro, expiraEm: pastExpiry),
      ),
      isFalse,
    );
    expect(
      reportBrandingEnabledForUserPlan(
        plan(tipo: PlanoTipo.prata, ativo: false),
      ),
      isFalse,
    );
  });

  test('admin sempre libera, mesmo vencido', () {
    expect(
      reportBrandingEnabledForUserPlan(
        plan(tipo: PlanoTipo.bronze, expiraEm: pastExpiry, isAdmin: true),
      ),
      isTrue,
    );
  });

  test('plano ainda não lido ou sem usuário fica nulo', () {
    expect(reportBrandingEntitlementForPlan(null), isNull);
    expect(reportBrandingEntitlementForPlan(UserPlan.free(userId: '')), isNull);
  });
}
