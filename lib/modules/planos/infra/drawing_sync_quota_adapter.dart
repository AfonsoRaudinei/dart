import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:soloforte_app/core/contracts/i_drawing_sync_quota.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';

import 'user_plan_admin_resolver.dart';

/// Lê [UserPlan.limiteTalhoesSincronizados] após [UserPlanAdminResolver.stamp].
class DrawingSyncQuotaAdapter implements IDrawingSyncQuota {
  const DrawingSyncQuotaAdapter(this._plan);

  final UserPlan _plan;

  /// Fail-closed enquanto o plano com admin ainda não resolveu (fase 3).
  factory DrawingSyncQuotaAdapter.pending() =>
      DrawingSyncQuotaAdapter(UserPlan.free(userId: ''));

  /// Plano efetivo para cota: admin+perfis quando pronto; senão [planoAtivo] + JWT.
  static UserPlan? resolveEffectivePlan({
    UserPlan? planWithAdmin,
    UserPlan? planoAtivo,
    User? user,
  }) {
    if (planWithAdmin != null) return planWithAdmin;
    if (planoAtivo != null) {
      return UserPlanAdminResolver.stampJwt(planoAtivo, user);
    }
    return null;
  }

  static IDrawingSyncQuota fromProviders({
    UserPlan? planWithAdmin,
    UserPlan? planoAtivo,
    User? user,
  }) {
    final plan = resolveEffectivePlan(
      planWithAdmin: planWithAdmin,
      planoAtivo: planoAtivo,
      user: user,
    );
    if (plan == null) return DrawingSyncQuotaAdapter.pending();
    return DrawingSyncQuotaAdapter(plan);
  }

  @override
  int? get cloudTalhaoLimit => _plan.limiteTalhoesSincronizados;
}