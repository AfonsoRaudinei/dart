import '../../domain/entities/user_plan.dart';
import '../../domain/enums/plano_tipo.dart';

int _tierRank(PlanoTipo tipo) {
  switch (tipo) {
    case PlanoTipo.ouro:
      return 3;
    case PlanoTipo.prata:
      return 2;
    case PlanoTipo.bronze:
      return 1;
  }
}

UserPlan _pickByTierThenExpira(Iterable<UserPlan> plans) {
  final sorted = plans.toList()
    ..sort((a, b) {
      final tier = _tierRank(b.plano).compareTo(_tierRank(a.plano));
      if (tier != 0) return tier;
      return b.expiraEm.compareTo(a.expiraEm);
    });
  return sorted.first;
}

/// Escolhe o plano ativo vigente — paridade SQL [drawing_sync_quota_limit].
///
/// Sem vigência (`expira_em <= now`): devolve a linha `ativo` com maior
/// [UserPlan.expiraEm] (rótulo expirado / pins ocultos). [UserPlan.free] só
/// sem candidatos ou sem nenhuma linha `ativo`.
UserPlan pickActiveUserPlan(Iterable<UserPlan> candidates, String userId) {
  final list = candidates.toList();
  if (list.isEmpty) return UserPlan.free(userId: userId);

  final ativos = list.where((p) => p.ativo).toList();
  if (ativos.isEmpty) return UserPlan.free(userId: userId);

  final now = DateTime.now();
  final eligible = ativos.where((p) => p.expiraEm.isAfter(now)).toList();
  if (eligible.isNotEmpty) return _pickByTierThenExpira(eligible);

  ativos.sort((a, b) => b.expiraEm.compareTo(a.expiraEm));
  return ativos.first;
}