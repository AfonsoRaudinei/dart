import '../../domain/entities/user_plan.dart';
import '../../domain/enums/plano_tipo.dart';

/// Escolhe o plano ativo vigente — paridade SQL [drawing_sync_quota_limit].
UserPlan pickActiveUserPlan(Iterable<UserPlan> candidates, String userId) {
  final now = DateTime.now();
  final eligible = candidates
      .where((p) => p.ativo && p.expiraEm.isAfter(now))
      .toList();
  if (eligible.isEmpty) return UserPlan.free(userId: userId);

  int tierRank(PlanoTipo tipo) {
    switch (tipo) {
      case PlanoTipo.ouro:
        return 3;
      case PlanoTipo.prata:
        return 2;
      case PlanoTipo.bronze:
        return 1;
    }
  }

  eligible.sort((a, b) {
    final tier = tierRank(b.plano).compareTo(tierRank(a.plano));
    if (tier != 0) return tier;
    return b.expiraEm.compareTo(a.expiraEm);
  });
  return eligible.first;
}