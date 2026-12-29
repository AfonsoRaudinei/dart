import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';

/// Marca própria nos relatórios (ADR-012, Adendo 3).
///
/// Nulo quando o plano ainda não veio ou é o gratuito provisório sem usuário.
bool? reportBrandingEntitlementForPlan(UserPlan? plan) {
  if (plan == null || plan.userId.isEmpty) return null;
  return reportBrandingEnabledForUserPlan(plan);
}

/// Admin sempre. Plano pago (Bronze, Prata ou Ouro) ativo e não vencido.
/// Gratuito, vencido ou inativo: não.
bool reportBrandingEnabledForUserPlan(UserPlan plan) {
  if (plan.isAdmin) return true;
  if (plan.id == 'free') return false;
  return plan.ativo && !plan.expirado;
}
