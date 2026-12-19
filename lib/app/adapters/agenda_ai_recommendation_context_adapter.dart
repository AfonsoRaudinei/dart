import 'package:soloforte_app/core/contracts/agenda_ai_recommendation_context.dart';
import 'package:soloforte_app/core/contracts/i_agenda_ai_recommendation_context_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/modules/agenda/data/repositories/agenda_repository.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_meta.dart';
import 'package:soloforte_app/modules/carteira/domain/repositories/i_carteira_repository.dart';

/// Composição app-level: carteira + agenda + IClientLookup. ADR-046.
class AgendaAiRecommendationContextAdapter
    implements IAgendaAiRecommendationContextLookup {
  AgendaAiRecommendationContextAdapter({
    required ICarteiraRepository carteiraRepository,
    required AgendaRepository agendaRepository,
    required IClientLookup clientLookup,
  }) : _carteiraRepository = carteiraRepository,
       _agendaRepository = agendaRepository,
       _clientLookup = clientLookup;

  final ICarteiraRepository _carteiraRepository;
  final AgendaRepository _agendaRepository;
  final IClientLookup _clientLookup;

  @override
  Future<AgendaAiRecommendationContext> buildForUser(String userId) async {
    final safra = await _carteiraRepository.getSafraAtiva(userId);
    if (safra == null) {
      throw StateError('Crie uma safra ativa para habilitar sugestões da IA.');
    }

    final clients = await _clientLookup.listAtivos();
    if (clients.isEmpty) {
      throw StateError(
        'Cadastre ao menos 1 cliente para receber sugestões da IA.',
      );
    }

    final ativas = {
      for (final c in await _carteiraRepository.getCategorias(userId)) c.id,
    };
    final metas = (await _carteiraRepository.getMetasBySafra(
      safra.id,
      userId,
    )).where((m) => ativas.contains(m.categoriaId)).toList(growable: false);
    if (metas.isEmpty) {
      throw StateError(
        'Configure metas da carteira para liberar recomendações da IA.',
      );
    }

    final (target, targetAchieved) = await _selectTargetMeta(
      metas,
      safra.id,
      userId,
    );

    // Fonte: lançamentos da safra ativa (a tabela legada não é mais usada).
    final percentuais = await _carteiraRepository.getClosedPercentTodos(
      userId,
      safra.id,
    );
    final events = await _agendaRepository.getAllEvents();

    final opportunities = <AgendaAiClientOpportunity>[];
    for (final client in clients) {
      final pct = percentuais['${client.id}_${target.categoriaId}'] ?? 0.0;
      if (pct >= 100) continue;
      opportunities.add(
        AgendaAiClientOpportunity(
          clientId: client.id,
          clientName: client.name,
          categoryId: target.categoriaId,
          categoryProgressPercent: pct,
          categoryAchievedValue: pct <= 0
              ? 0
              : await _carteiraRepository.getRealizadoByClienteCategoriaSafra(
                  client.id,
                  target.categoriaId,
                  safra.id,
                  userId,
                ),
          lastVisitAt: _lastVisitAt(events, client.id),
        ),
      );
    }

    return AgendaAiRecommendationContext(
      userId: userId,
      targetCategoryId: target.categoriaId,
      annualTargetValue: target.quantidade,
      annualAchievedValue: targetAchieved,
      opportunities: opportunities,
    );
  }

  /// Categoria mais distante da meta em proporção (unidades diferentes não se
  /// comparam em volume).
  Future<(CarteiraMeta, double)> _selectTargetMeta(
    List<CarteiraMeta> metas,
    String safraId,
    String userId,
  ) async {
    var selected = (metas.first, 0.0);
    var maxGap = -1.0;

    for (final meta in metas) {
      final achieved = await _carteiraRepository.getRealizadoBySafraCategoria(
        safraId,
        meta.categoriaId,
        userId,
      );
      final gap = meta.quantidade <= 0
          ? 0.0
          : (1 - achieved / meta.quantidade).clamp(0.0, 1.0);
      if (gap > maxGap) {
        maxGap = gap;
        selected = (meta, achieved);
      }
    }

    return selected;
  }

  DateTime? _lastVisitAt(List<dynamic> events, String clienteId) {
    DateTime? last;
    for (final event in events) {
      if (event.clienteId != clienteId) continue;
      final dt = event.dataInicioPlanejada as DateTime;
      if (last == null || dt.isAfter(last)) {
        last = dt;
      }
    }
    return last;
  }
}
