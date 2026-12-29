import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/session/session_controller.dart';
import '../../../planos/domain/entities/user_plan.dart';
import '../../../planos/presentation/providers/plano_providers.dart';
import '../../data/repositories/i_marketing_case_repository.dart';
import '../../data/repositories/marketing_case_repository_impl.dart';
import '../../data/services/marketing_sync_service.dart';
import '../../domain/entities/campo_teste_case_seed.dart';
import '../../domain/entities/marketing_case.dart';
import '../../domain/enums/marketing_case_status.dart';
import '../../domain/enums/plano_marketing.dart';
import '../../domain/marketing_map_pin_dedup.dart';
import '../../domain/marketing_producer_republicacao.dart';
import '../../domain/marketing_visibility_policy.dart';
import 'package:soloforte_app/core/access/producer_content_visibility.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';

// ── Repositório ────────────────────────────────────────────────
final marketingCaseRepositoryProvider = Provider<IMarketingCaseRepository>((
  ref,
) {
  return MarketingCaseRepositoryImpl(Supabase.instance.client);
});

// ── Sync Service ───────────────────────────────────────────────
final marketingSyncServiceProvider = Provider<MarketingSyncService>((ref) {
  final repo = ref.watch(marketingCaseRepositoryProvider);
  return MarketingSyncService(repo);
});

/// Falha de limite do plano ao publicar (cases ativos no mapa).
class MarketingPlanLimitException implements Exception {
  MarketingPlanLimitException({
    required this.metal,
    required this.limite,
    required this.publicados,
  });

  final String metal;
  final int limite;
  final int publicados;

  @override
  String toString() =>
      'MarketingPlanLimitException(metal: $metal, limite: $limite, publicados: $publicados)';
}

int marketingPublishedActiveCount(
  List<MarketingCase> cases, {
  String? excludeCaseId,
}) {
  return cases
      .where(
        (c) =>
            c.id != excludeCaseId &&
            c.status == MarketingCaseStatus.published &&
            c.ativo &&
            c.deletadoEm == null,
      )
      .length;
}

/// Publicações para outros usuários: `published` com janela pública (`liberado_em`).
///
/// Case privado (`liberadoEm` nulo) não gasta cota.
int marketingPublishedActiveCountForMetal(
  List<MarketingCase> cases, {
  required String metal,
  String? excludeCaseId,
}) {
  final normalized = metal.toLowerCase();
  return cases
      .where(
        (c) =>
            c.id != excludeCaseId &&
            c.status == MarketingCaseStatus.published &&
            c.ativo &&
            c.deletadoEm == null &&
            c.liberadoEm != null &&
            c.visibilidade.name == normalized,
      )
      .length;
}

bool marketingPublishBlockedByPlan({
  required UserPlan plano,
  required List<MarketingCase> cases,
  required String publishingCaseId,
  required PlanoMarketing visibilidade,
}) {
  if (plano.isAdmin) return false;
  final metal = visibilidade.name;
  final limite = plano.cotaPublicacaoPorMetal(metal);
  if (limite <= 0) return true;
  final publicados = marketingPublishedActiveCountForMetal(
    cases,
    metal: metal,
    excludeCaseId: publishingCaseId,
  );
  return publicados >= limite;
}

/// Grava `liberado_em` / `publico_ate` ao publicar com plano pago e gate ok.
///
/// Sem metal escolhido (`publicarParaOutros` falso) ou sem plano pago
/// (seletor travado) o case segue `published` e a janela pública é apagada:
/// o pin fica só no mapa do autor e não gasta cota.
MarketingCase marketingCaseComLiberacaoSeElegivel({
  required MarketingCase marketingCase,
  required UserPlan plano,
  required bool skipPlanLimit,
  bool publicarParaOutros = true,
}) {
  if (!publicarParaOutros) {
    return marketingCase.copyWith(clearLiberadoEm: true, clearPublicoAte: true);
  }
  if (skipPlanLimit) return marketingCase;
  if (marketingCase.status != MarketingCaseStatus.published) {
    return marketingCase;
  }
  if (MarketingVisibilityPolicy.seletorTotalmenteTravado(plano)) {
    return marketingCase.copyWith(clearLiberadoEm: true, clearPublicoAte: true);
  }
  if (!MarketingVisibilityPolicy.metaisSelecionaveis(
    plano,
  ).contains(marketingCase.visibilidade)) {
    return marketingCase;
  }
  if (marketingCase.liberadoEm != null) {
    return marketingCase;
  }

  final liberadoEm = DateTime.now().toUtc();
  final publicoAte = MarketingVisibilityPolicy.publicoAteParaMetal(
    marketingCase.visibilidade,
    liberadoEm,
  );
  return marketingCase.copyWith(liberadoEm: liberadoEm, publicoAte: publicoAte);
}

/// Liga ou desliga o metal ao salvar a edição.
///
/// Seletor travado não mexe na janela. Sem metal, o pin volta a ser só do autor.
/// O mesmo metal já publicado mantém a janela. Metal novo abre janela nova
/// e respeita a cota.
class EdicaoMetalResultado {
  const EdicaoMetalResultado.ok(this.caso)
    : bloqueado = false,
      limite = null,
      metal = null;

  const EdicaoMetalResultado.bloqueado({
    required this.caso,
    required this.limite,
    required this.metal,
  }) : bloqueado = true;

  final MarketingCase caso;
  final bool bloqueado;
  final int? limite;
  final String? metal;
}

EdicaoMetalResultado resolverMetalNaEdicao({
  required MarketingCase editado,
  required PlanoMarketing? metalEscolhido,
  required MarketingCase original,
  required UserPlan plano,
  required List<MarketingCase> cases,
  required bool seletorTravado,
  DateTime? agora,
}) {
  if (seletorTravado) {
    return EdicaoMetalResultado.ok(
      editado.copyWith(
        visibilidade: original.visibilidade,
        liberadoEm: original.liberadoEm,
        publicoAte: original.publicoAte,
        clearLiberadoEm: original.liberadoEm == null,
        clearPublicoAte: original.publicoAte == null,
      ),
    );
  }

  if (metalEscolhido == null) {
    return EdicaoMetalResultado.ok(
      editado.copyWith(
        visibilidade: MarketingVisibilityPolicy.valorTecnicoSemSelecaoUi(),
        clearLiberadoEm: true,
        clearPublicoAte: true,
      ),
    );
  }

  final mesmaJanela =
      original.liberadoEm != null && metalEscolhido == original.visibilidade;
  if (mesmaJanela) {
    return EdicaoMetalResultado.ok(
      editado.copyWith(
        visibilidade: metalEscolhido,
        liberadoEm: original.liberadoEm,
        publicoAte: original.publicoAte,
      ),
    );
  }

  if (marketingPublishBlockedByPlan(
    plano: plano,
    cases: cases,
    publishingCaseId: original.id,
    visibilidade: metalEscolhido,
  )) {
    return EdicaoMetalResultado.bloqueado(
      caso: editado,
      limite: plano.cotaPublicacaoPorMetal(metalEscolhido.name),
      metal: metalEscolhido.name,
    );
  }

  final liberadoEm = (agora ?? DateTime.now()).toUtc();
  return EdicaoMetalResultado.ok(
    editado.copyWith(
      visibilidade: metalEscolhido,
      liberadoEm: liberadoEm,
      publicoAte: MarketingVisibilityPolicy.publicoAteParaMetal(
        metalEscolhido,
        liberadoEm,
      ),
    ),
  );
}

/// Resultado detalhado de [MarketingCasesNotifier.publishCaseDetailed].
class PublishOutcome {
  const PublishOutcome.success(this.publishedCase)
    : error = null,
      savedForOfflineSync = false,
      revertedToDraft = false;

  const PublishOutcome.failure(
    this.error, {
    this.savedForOfflineSync = false,
    this.revertedToDraft = false,
  }) : publishedCase = null;

  final MarketingCase? publishedCase;
  final Object? error;

  /// Falha transitória: case permanece `published` + `pending_sync` para retry.
  final bool savedForOfflineSync;

  /// Falha permanente: case revertido para `draft` + `local_only`.
  final bool revertedToDraft;

  bool get isSuccess => publishedCase != null;
}

/// Falha transitória de rede — offline-first legítimo (mantém published + pending_sync).
bool isTransientNetworkPublishError(Object? error) {
  if (error == null) return false;
  return error is SocketException ||
      error is TimeoutException ||
      error is HttpException ||
      error is ClientException;
}

// ── State do provider: a lista de cases ───────────────────────
class MarketingCasesNotifier
    extends StateNotifier<AsyncValue<List<MarketingCase>>> {
  final IMarketingCaseRepository _repository;
  final MarketingSyncService _syncService;
  final Ref? _ref;
  Future<void>? _activeLoad;

  MarketingCasesNotifier(this._repository, this._syncService, [this._ref])
    : super(const AsyncLoading());

  /// Carrega os cases (cache local com fallback remoto)
  Future<void> load({bool forceSync = false}) async {
    final activeLoad = _activeLoad;
    if (activeLoad != null) return activeLoad;

    final loadFuture = _loadLocalFirst(forceSync: forceSync);
    _activeLoad = loadFuture;
    return loadFuture.whenComplete(() {
      _activeLoad = null;
    });
  }

  Future<void> _loadLocalFirst({required bool forceSync}) async {
    List<MarketingCase> localCases = const [];

    try {
      localCases = await _repository.getLocalCases();
      if (localCases.isNotEmpty) {
        state = AsyncData(localCases);
      } else {
        state = const AsyncLoading();
      }

      final cases = await _syncService.getCases(forceSync: true);
      state = AsyncData(cases);
    } catch (e, st) {
      if (localCases.isNotEmpty) {
        AppLogger.error(
          'Erro ao sincronizar MarketingCase; mantendo cache local',
          tag: 'MarketingProvider',
          error: e,
          stackTrace: st,
        );
        state = AsyncData(localCases);
        return;
      }

      if (forceSync) {
        state = AsyncError(e, st);
        return;
      }

      try {
        final fallbackCases = await _syncService.getCases(forceSync: false);
        state = AsyncData(fallbackCases);
      } catch (_) {
        state = AsyncError(e, st);
      }
    }
  }

  /// Envia o case ao Supabase, atualiza a lista imediatamente (optimistic).
  /// Em falha, preserva o erro original para a UI classificar a causa.
  ///
  /// [publicarParaOutros] nulo usa [MarketingCase.publicarParaOutros].
  /// Os dois nulos publicam para outros quando o plano permitir (chamadas antigas).
  Future<PublishOutcome> publishCaseDetailed(
    MarketingCase newCase, {
    bool? publicarParaOutros,
  }) async {
    final querPublicar =
        publicarParaOutros ?? newCase.publicarParaOutros ?? true;
    var skipPlanLimit = false;
    UserPlan plano = UserPlan.free(userId: '');
    if (newCase.status == MarketingCaseStatus.published && _ref != null) {
      try {
        plano = await _ref.read(planoAtivoProvider.future);
      } catch (e, st) {
        AppLogger.error(
          'Erro ao checar limite do plano antes de publicar',
          tag: 'MarketingProvider',
          error: e,
          stackTrace: st,
        );
        // Fail-open: sem plano em cache não aplica teto local; servidor na sync.
        skipPlanLimit = true;
        plano = UserPlan.free(userId: '');
      }
      final cases = state.valueOrNull ?? [];
      final metal = newCase.visibilidade.name;
      // Cota 0 continua bloqueando publicação para outros (`marketingPublishBlockedByPlan`).
      // Sem metal escolhido, ou seletor travado, segue para saveCase sem janela pública.
      final criacaoPrivadaSemCotaPublica =
          !querPublicar ||
          (!skipPlanLimit &&
              MarketingVisibilityPolicy.seletorTotalmenteTravado(plano));
      if (!skipPlanLimit &&
          !criacaoPrivadaSemCotaPublica &&
          marketingPublishBlockedByPlan(
            plano: plano,
            cases: cases,
            publishingCaseId: newCase.id,
            visibilidade: newCase.visibilidade,
          )) {
        final limite = plano.cotaPublicacaoPorMetal(metal);
        return PublishOutcome.failure(
          MarketingPlanLimitException(
            metal: metal,
            limite: limite,
            publicados: marketingPublishedActiveCountForMetal(
              cases,
              metal: metal,
              excludeCaseId: newCase.id,
            ),
          ),
        );
      }
    }

    final caseToPublish = marketingCaseComLiberacaoSeElegivel(
      marketingCase: newCase,
      plano: plano,
      skipPlanLimit: skipPlanLimit,
      publicarParaOutros: querPublicar,
    );

    // 1. Optimistic update idempotente por id (retry não duplica)
    final previousCases = state.valueOrNull ?? [];
    final withoutDuplicate = previousCases
        .where((c) => c.id != caseToPublish.id)
        .toList(growable: false);
    state = AsyncData([...withoutDuplicate, caseToPublish]);

    try {
      // 2. Enviar ao Supabase
      final savedCase = await _repository.saveCase(caseToPublish);

      // 3. Substituir o case temporário pelo definitivo (syncStatus=synced)
      final updatedCases = state.valueOrNull ?? [];
      state = AsyncData(
        updatedCases
            .map((c) => c.id == caseToPublish.id ? savedCase : c)
            .toList(),
      );

      return PublishOutcome.success(savedCase);
    } catch (e, st) {
      AppLogger.error('Erro ao publicar case', error: e, stackTrace: st);
      final updatedCases = state.valueOrNull ?? [];
      final isTransient = isTransientNetworkPublishError(e);
      var draftPersisted = false;

      if (isTransient) {
        // Offline-first: mantém published + pending_sync para retry automático
        state = AsyncData(
          updatedCases
              .map(
                (c) => c.id == caseToPublish.id
                    ? MarketingCase.fromJson({
                        ...caseToPublish.toJson(),
                        'sync_status': 'pending_sync',
                      })
                    : c,
              )
              .toList(),
        );
      } else {
        // Erro permanente (sessão, RLS, schema): reverte para draft recuperável
        final draftCase = MarketingCase.fromJson({
          ...caseToPublish.toJson(),
          'status': MarketingCaseStatus.draft.toValue(),
          'sync_status': 'local_only',
        });
        state = AsyncData(
          updatedCases
              .map((c) => c.id == caseToPublish.id ? draftCase : c)
              .toList(),
        );
        try {
          await _repository.saveAsDraft(draftCase);
          draftPersisted = true;
        } catch (draftError, draftSt) {
          AppLogger.error(
            'Erro ao reverter case para rascunho após falha permanente',
            tag: 'MarketingProvider',
            error: draftError,
            stackTrace: draftSt,
          );
        }
      }
      return PublishOutcome.failure(
        e,
        savedForOfflineSync: isTransient,
        revertedToDraft: draftPersisted,
      );
    }
  }

  /// Wrapper de compatibilidade — retorna `null` em qualquer falha.
  Future<MarketingCase?> publishCase(
    MarketingCase newCase, {
    bool? publicarParaOutros,
  }) async {
    final outcome = await publishCaseDetailed(
      newCase,
      publicarParaOutros: publicarParaOutros,
    );
    return outcome.publishedCase;
  }

  /// Clone em rascunho para o produtor publicar com o plano dele (`source_case_id`).
  Future<MarketingCase> republicarComoProdutor(
    MarketingCase fonte, {
    required Set<String> authorizedClientIds,
  }) async {
    final currentUserId = LocalSessionIdentity.resolveUserId();
    if (currentUserId.isEmpty) {
      throw StateError('Usuario nao autenticado.');
    }

    final owner = fonte.ownerUserId;
    if (owner == null || owner.isEmpty || owner == currentUserId) {
      throw StateError('Republicacao apenas de case de outro autor.');
    }
    if (fonte.liberadoEm == null) {
      throw StateError('Case ainda não liberado para republicação.');
    }
    if (!ProducerContentVisibility.ownsOrLinkedClient(
      currentUserId: currentUserId,
      ownerUserId: owner,
      clientId: fonte.clientId,
      authorizedClientIds: authorizedClientIds,
    )) {
      throw StateError('Sem vinculo no cliente do case.');
    }

    final cases = state.valueOrNull ?? [];
    final groupRootId = marketingCaseGroupRootId(fonte);
    if (producerJaRepublicouFonte(
      cases: cases,
      groupRootId: groupRootId,
      currentUserId: currentUserId,
    )) {
      throw StateError('Já existe republicação sua deste case.');
    }

    PlanoMarketing visibilidade = PlanoMarketing.bronze;
    if (_ref != null) {
      try {
        final plan = await _ref.read(planoAtivoProvider.future);
        visibilidade =
            MarketingVisibilityPolicy.metalInicialNovoCase(plan) ??
            PlanoMarketing.bronze;
      } catch (e, st) {
        AppLogger.error(
          'Erro ao ler plano para metal inicial da republicacao',
          tag: 'MarketingProvider',
          error: e,
          stackTrace: st,
        );
      }
    }

    final now = DateTime.now().toUtc();
    final clone = fonte.copyWith(
      id: const Uuid().v4(),
      ownerUserId: currentUserId,
      sourceCaseId: groupRootId,
      visibilidade: visibilidade,
      status: MarketingCaseStatus.draft,
      syncStatus: 'local_only',
      clearLiberadoEm: true,
      clearPublicoAte: true,
      criadoEm: now,
      atualizadoEm: now,
    );

    return saveAsDraft(clone);
  }

  /// Salva o case como rascunho (apenas local, não sincroniza)
  Future<MarketingCase> saveAsDraft(MarketingCase newCase) async {
    try {
      final draftCase = await _repository.saveAsDraft(newCase);

      final currentCases = state.valueOrNull ?? [];
      final index = currentCases.indexWhere((c) => c.id == draftCase.id);
      if (index < 0) {
        state = AsyncData([...currentCases, draftCase]);
      } else {
        final updated = List<MarketingCase>.from(currentCases);
        updated[index] = draftCase;
        state = AsyncData(updated);
      }

      return draftCase;
    } catch (e, st) {
      AppLogger.error('Erro ao salvar rascunho', error: e, stackTrace: st);
      rethrow;
    }
  }

  /// Reconcilia pins publicados offline (`pending_sync`) com o plano atual.
  ///
  /// Nunca faz hard-delete: demote via [saveAsDraft].
  /// - Sem plano pago ou plano expirado/inativo (seletor travado): não rebaixa.
  ///   O case privado `pending_sync` permanece `published`.
  /// - Acima da cota do metal pago: demote os `pending_sync` com `liberado_em`
  ///   mais novos até caber. Case privado e os já `synced` ficam.
  Future<void> reconcileOfflinePublishes(UserPlan plano) async {
    final currentCases = List<MarketingCase>.from(
      state.valueOrNull ?? const [],
    );
    if (currentCases.isEmpty) return;

    bool isPendingPublished(MarketingCase c) =>
        c.syncStatus == 'pending_sync' &&
        c.status == MarketingCaseStatus.published;

    if (MarketingVisibilityPolicy.seletorTotalmenteTravado(plano)) {
      return;
    }

    if (plano.isAdmin) return;

    for (final visibilidade in PlanoMarketing.values) {
      final metal = visibilidade.name;
      final limite = plano.cotaPublicacaoPorMetal(metal);
      if (limite >= 999999) continue;

      final publishedMetal = currentCases
          .where(
            (c) =>
                c.status == MarketingCaseStatus.published &&
                c.ativo &&
                c.deletadoEm == null &&
                c.liberadoEm != null &&
                c.visibilidade == visibilidade,
          )
          .toList();

      final overflow = publishedMetal.length - limite;
      if (overflow <= 0) continue;

      final pendingNewest = publishedMetal.where(isPendingPublished).toList()
        ..sort((a, b) => b.atualizadoEm.compareTo(a.atualizadoEm));

      for (final c in pendingNewest.take(overflow)) {
        try {
          await saveAsDraft(c);
        } catch (e, st) {
          AppLogger.error(
            'Falha ao rebaixar case ${c.id} acima da cota $metal do plano',
            tag: 'MarketingProvider',
            error: e,
            stackTrace: st,
          );
        }
      }
    }
  }

  /// Vincula o polígono de teste recém-desenhado a um case que já existe.
  /// Nome e área do talhão só entram quando o case ainda não os tem.
  Future<bool> vincularCampoTeste(
    String caseId,
    CampoTesteCaseSeed seed,
  ) async {
    final cases = state.valueOrNull ?? [];
    final atual = cases.where((c) => c.id == caseId).firstOrNull;
    if (atual == null) return false;
    final nome = atual.nomeTalhao?.trim() ?? '';
    await updateCase(
      atual.copyWith(
        drawingId: seed.drawingId,
        nomeTalhao: nome.isEmpty ? seed.nome : null,
        tamanhoHa: atual.tamanhoHa ?? seed.areaHa,
      ),
    );
    return true;
  }

  /// Atualiza um case existente mantendo o fluxo offline-first.
  Future<void> updateCase(MarketingCase updatedCase) async {
    final previousCases = state.valueOrNull ?? [];
    final optimisticCase = MarketingCase.fromJson({
      ...updatedCase.toJson(),
      'sync_status': 'pending_sync',
      'atualizado_em': DateTime.now().toUtc().toIso8601String(),
    });

    state = AsyncData(
      previousCases
          .map((c) => c.id == optimisticCase.id ? optimisticCase : c)
          .toList(),
    );

    try {
      await _repository.updateCase(optimisticCase);
    } catch (e, st) {
      AppLogger.error('Erro ao atualizar case', error: e, stackTrace: st);
      state = AsyncData(previousCases);
      rethrow;
    }

    try {
      await load(forceSync: true);
    } catch (e, st) {
      AppLogger.error(
        'Erro ao recarregar após update de case; mantendo estado otimista',
        tag: 'MarketingProvider',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Publica um rascunho existente (muda status de draft para published)
  Future<MarketingCase?> publishDraft(MarketingCase draft) async {
    if (draft.status != MarketingCaseStatus.draft) {
      throw Exception('Apenas rascunhos podem ser publicados via publishDraft');
    }

    // Atualiza o status para published e tenta enviar ao Supabase
    final publishedCase = MarketingCase.fromJson({
      ...draft.toJson(),
      'status': MarketingCaseStatus.published.toValue(),
      'atualizado_em': DateTime.now().toIso8601String(),
    });

    return publishCase(publishedCase, publicarParaOutros: false);
  }

  /// Exclusão lógica offline-first: remove da lista visível e enfileira sync.
  Future<void> deleteCase(String id) async {
    final previousCases = state.valueOrNull ?? [];
    final index = previousCases.indexWhere((c) => c.id == id);
    if (index < 0) return;

    final existing = previousCases[index];
    final now = DateTime.now().toUtc();
    final optimisticDeleted = MarketingCase.fromJson({
      ...existing.toJson(),
      'deletado_em': now.toIso8601String(),
      'ativo': false,
      'sync_status': 'pending_sync',
      'atualizado_em': now.toIso8601String(),
    });

    state = AsyncData(
      previousCases.map((c) => c.id == id ? optimisticDeleted : c).toList(),
    );

    try {
      final synced = await _repository.softDelete(id);
      final updatedCases = state.valueOrNull ?? [];
      state = AsyncData(
        updatedCases.map((c) => c.id == id ? synced : c).toList(),
      );
    } catch (e, st) {
      AppLogger.error('Erro ao excluir case', error: e, stackTrace: st);
      state = AsyncData(previousCases);
      rethrow;
    }
  }

  /// Re-tenta o upload em lote de todos os cases que estão marcados como pending_sync
  Future<void> retryPendingCases() async {
    final currentCases = state.valueOrNull ?? [];
    final pendingCases = currentCases
        .where((c) => c.syncStatus == 'pending_sync')
        .toList();

    if (pendingCases.isEmpty) return;

    bool anyUpdated = false;
    List<MarketingCase> updatedList = List.from(currentCases);

    for (final pending in pendingCases) {
      try {
        final savedCase = await _repository.saveCase(pending);
        // Atualizar na lista local
        final index = updatedList.indexWhere((c) => c.id == pending.id);
        if (index != -1) {
          updatedList[index] = savedCase;
        }
        anyUpdated = true;
      } catch (e) {
        AppLogger.error(
          'Falha ao re-tentar upload do case ${pending.id}',
          error: e,
        );
      }
    }

    if (anyUpdated) {
      state = AsyncData(updatedList);
    }
  }
}

// ── Provider principal ─────────────────────────────────────────
final marketingCasesProvider =
    StateNotifierProvider<
      MarketingCasesNotifier,
      AsyncValue<List<MarketingCase>>
    >((ref) {
      ref.keepAlive();
      final repo = ref.watch(marketingCaseRepositoryProvider);
      final sync = ref.watch(marketingSyncServiceProvider);
      final notifier = MarketingCasesNotifier(repo, sync, ref);

      // Listener para re-tentar upload de pending_sync quando voltar a conexão
      ref.listen<AsyncValue<bool>>(connectivityStateProvider, (previous, next) {
        final wasDisconnected = previous?.value == false || previous == null;
        final isConnectedNow = next.value == true;

        if (wasDisconnected && isConnectedNow) {
          unawaited(() async {
            try {
              ref.invalidate(planoAtivoProvider);
              final plano = await ref.read(planoAtivoProvider.future);
              await notifier.reconcileOfflinePublishes(plano);
            } catch (e, st) {
              AppLogger.error(
                'Falha ao reconciliar pins offline após reconexão',
                tag: 'MarketingProvider',
                error: e,
                stackTrace: st,
              );
            }
            await notifier.retryPendingCases();
          }());
        }
      });

      // Auto-load na criação
      notifier.load();
      return notifier;
    });

// ignore: unused_element
final _marketingLogoutInvalidationRegistration = () {
  SessionController.registerLogoutInvalidation(
    key: 'marketingCasesProvider',
    invalidate: (ref) => ref.invalidate(marketingCasesProvider),
  );
  return true;
}();

// ── Provider de rascunhos ──────────────────────────────────────
/// Retorna apenas os cases com status=draft
final draftCasesProvider = Provider.autoDispose<List<MarketingCase>>((ref) {
  final allCases = ref.watch(marketingCasesProvider).valueOrNull ?? [];
  return allCases.where((c) => c.status == MarketingCaseStatus.draft).toList();
});

// ── Provider de cases publicados (pins no mapa privado) ─────────
/// Cases publicados visíveis como pin no mapa logado.
///
/// Filtra por status/atividade e, em leitura, oculta pins se o plano estiver
/// expirado ou inativo (admin sempre vê). Plano carregando ou erro → fail-open
/// (mantém pins como hoje).
final publishedCasesProvider = Provider.autoDispose<List<MarketingCase>>((ref) {
  final allCases = ref.watch(marketingCasesProvider).valueOrNull ?? [];
  final published = allCases
      .where(
        (c) =>
            c.status == MarketingCaseStatus.published &&
            c.ativo &&
            c.deletadoEm == null,
      )
      .toList();

  final planAsync = ref.watch(planoAtivoProvider);

  final hidePinsForPlan = planAsync.when(
    data: (plano) => plano.ocultaPinsMarketingNoMapa,
    loading: () => false,
    error: (error, stackTrace) {
      AppLogger.error(
        'Erro ao ler plano para visibilidade de pins; mantendo pins visíveis',
        tag: 'MarketingProvider',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    },
  );

  if (hidePinsForPlan) return const [];
  return published;
});
