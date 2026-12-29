// ignore_for_file: use_build_context_synchronously
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/access/producer_create_context_resolver.dart';
import '../../../../core/contracts/i_active_visit_context_lookup.dart';
import '../../../../core/contracts/i_active_visit_context_lookup_provider.dart';
import '../../../../core/contracts/i_client_lookup_provider.dart';
import '../../../../core/contracts/i_farm_lookup_provider.dart';
import '../../../../core/contracts/i_producer_property_gateway_provider.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/session/user_role.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../../../../modules/marketing/domain/entities/marketing_case.dart';
import '../../../../modules/marketing/domain/enums/case_tipo.dart';
import '../../../../modules/marketing/domain/enums/marketing_case_status.dart';
import '../../../../modules/marketing/domain/marketing_visibility_policy.dart';
import '../../../../modules/marketing/presentation/providers/marketing_providers.dart';
import '../../../../modules/marketing/presentation/screens/novo_case_type_sheets.dart';
import '../../../../modules/marketing/presentation/widgets/draft_saved_sheet.dart';
import '../../../../modules/planos/domain/entities/user_plan.dart';
import '../../../../modules/planos/domain/plano_cache_unavailable_exception.dart';
import '../../../../modules/planos/presentation/providers/plano_providers.dart';
import '../../../../modules/settings/presentation/providers/user_profile_provider.dart';
import '../../../../ui/components/map/widgets/producer_map_context_card.dart';

/// Lança o fluxo completo de criação de novo case a partir de um long-press
/// no mapa. Verifica plano ativo, limite de cases e exibe os sheets adequados.
class NovoCaseModalLauncher {
  const NovoCaseModalLauncher._();

  static Future<void> launch({
    required LatLng position,
    required BuildContext context,
    required WidgetRef ref,
    CaseTipo? initialTipo,
  }) async {
    final v = SoloForteSheetVisuals.of(context);
    if (!context.mounted) return;
    final activeVisitContext = await _loadActiveVisitContext(
      ref,
      position: position,
    );
    if (!context.mounted) return;

    Future<void> handlePublicar(MarketingCase newCase) async {
      await submitCaseFromMap(context: context, ref: ref, newCase: newCase);
    }

    Widget buildCaseSheet() {
      final lat = position.latitude;
      final lng = position.longitude;
      void onClose() => Navigator.of(context).pop();

      switch (initialTipo) {
        case CaseTipo.resultado:
          return NovoResultadoCaseSheet(
            lat: lat,
            lng: lng,
            initialVisitContext: activeVisitContext,
            onClose: onClose,
            onPublicar: handlePublicar,
          );
        case CaseTipo.antesDepois:
          return NovoAntesDepoisCaseSheet(
            lat: lat,
            lng: lng,
            initialVisitContext: activeVisitContext,
            onClose: onClose,
            onPublicar: handlePublicar,
          );
        case CaseTipo.avaliacao:
          return NovoAntesDepoisCaseSheet(
            lat: lat,
            lng: lng,
            initialVisitContext: activeVisitContext,
            onClose: onClose,
            onPublicar: handlePublicar,
          );
        case null:
          return NovoResultadoCaseSheet(
            lat: lat,
            lng: lng,
            initialVisitContext: activeVisitContext,
            onClose: onClose,
            onPublicar: handlePublicar,
          );
      }
    }

    await showSoloForteSheet(
      context: context,
      showDragHandle: false,
      maxHeightFraction: 0.85,
      builder: (sheetContext) {
        final isIos = soloForteSheetIsIos(sheetContext);
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  width: v.handleSize.width,
                  height: v.handleSize.height,
                  decoration: BoxDecoration(
                    color: isIos
                        ? v.handleColor
                        : Theme.of(
                            sheetContext,
                          ).dividerColor.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Flexible(child: buildCaseSheet()),
            ],
          ),
        );
      },
    );
  }

  /// Publica case do mapa, cria case privado sem plano pago, ou salva rascunho
  /// quando a cota do metal pago foi atingida.
  static Future<void> submitCaseFromMap({
    required BuildContext context,
    required WidgetRef ref,
    required MarketingCase newCase,
  }) async {
    UserPlan plano;
    try {
      plano = await _resolvePlanoAtivo(ref);
    } catch (error) {
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      _closeSheetIfPossible(context);
      var savedDraft = false;
      var draftSaveFailed = false;
      try {
        await ref.read(marketingCasesProvider.notifier).saveAsDraft(newCase);
        savedDraft = true;
      } catch (error, stackTrace) {
        draftSaveFailed = true;
        AppLogger.error(
          'Erro ao salvar rascunho após falha na verificação do plano',
          tag: 'NovoCaseModalLauncher',
          error: error,
          stackTrace: stackTrace,
        );
      }
      if (!messenger.mounted) return;
      _showPlanoLookupError(
        messenger,
        ref,
        error,
        savedAsDraft: savedDraft,
        draftSaveFailed: draftSaveFailed,
      );
      return;
    }

    final querPublicar =
        (newCase.publicarParaOutros ?? true) &&
        !MarketingVisibilityPolicy.seletorTotalmenteTravado(plano);

    if (!querPublicar) {
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      _closeSheetIfPossible(context);
      await _publishFromMap(
        messenger: messenger,
        ref: ref,
        newCase: _asPublishedCase(newCase),
        sucessoSoNoMapaDoAutor: true,
        publicarParaOutros: false,
      );
      return;
    }

    if (plano.isAdmin) {
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      _closeSheetIfPossible(context);
      await _publishFromMap(
        messenger: messenger,
        ref: ref,
        newCase: _asPublishedCase(newCase),
        publicarParaOutros: true,
      );
      return;
    }

    final cases = ref.read(marketingCasesProvider).valueOrNull ?? [];
    final metal = newCase.visibilidade.name;
    final limite = plano.cotaPublicacaoPorMetal(metal);

    if (marketingPublishBlockedByPlan(
      plano: plano,
      cases: cases,
      publishingCaseId: newCase.id,
      visibilidade: newCase.visibilidade,
    )) {
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final sheetHost = _sheetHost(context);
      _closeSheetIfPossible(context);
      try {
        await ref.read(marketingCasesProvider.notifier).saveAsDraft(newCase);
      } catch (_) {
        if (!messenger.mounted) return;
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível salvar o rascunho. Tente novamente.',
            ),
          ),
        );
        return;
      }
      if (!messenger.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            limite <= 0
                ? 'Seu plano não permite cases ${metal.toUpperCase()}. '
                      'Salvo como Não gerado em Relatórios → Marketing.'
                : 'Limite de $limite cases ${metal.toUpperCase()} publicados. '
                      'Salvo como Não gerado em Relatórios → Marketing.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
      if (sheetHost.mounted) await DraftSavedSheet.show(sheetHost);
      return;
    }

    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    _closeSheetIfPossible(context);
    await _publishFromMap(
      messenger: messenger,
      ref: ref,
      newCase: _asPublishedCase(newCase),
      publicarParaOutros: true,
    );
  }

  /// Fecha a folha do case. Na raiz do teste (e fora de sheet) não há o que fechar.
  static void _closeSheetIfPossible(BuildContext context) {
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) navigator.pop();
  }

  /// Contexto que ainda tem Navigator depois de fechar a folha.
  /// O contexto do [ScaffoldMessenger] fica acima do Navigator.
  static BuildContext _sheetHost(BuildContext context) {
    final overlay = Navigator.maybeOf(context)?.overlay;
    final host = overlay?.context;
    if (host != null && host.mounted) return host;
    return context;
  }

  static Future<void> _publishFromMap({
    required ScaffoldMessengerState messenger,
    required WidgetRef ref,
    required MarketingCase newCase,
    bool sucessoSoNoMapaDoAutor = false,
    bool? publicarParaOutros,
  }) async {
    final outcome = await ref
        .read(marketingCasesProvider.notifier)
        .publishCaseDetailed(newCase, publicarParaOutros: publicarParaOutros);
    if (!messenger.mounted) return;
    _showPublishOutcome(
      messenger: messenger,
      ref: ref,
      outcome: outcome,
      caseToRetry: newCase,
      sucessoSoNoMapaDoAutor: sucessoSoNoMapaDoAutor,
    );
  }

  static MarketingCase _asPublishedCase(MarketingCase newCase) {
    return MarketingCase.fromJson({
      ...newCase.toJson(),
      'status': MarketingCaseStatus.published.toValue(),
      'atualizado_em': DateTime.now().toIso8601String(),
    });
  }

  static Future<UserPlan> _resolvePlanoAtivo(WidgetRef ref) async {
    final async = ref.read(planoAtivoProvider);
    if (async.hasValue && async.value != null) {
      return async.value!;
    }
    if (async.hasError) {
      throw async.error ?? Exception('Erro ao consultar plano');
    }
    return ref.read(planoAtivoProvider.future);
  }

  static Future<ActiveVisitContext?> loadActiveVisitContext(
    WidgetRef ref, {
    LatLng? position,
  }) {
    return _loadActiveVisitContext(ref, position: position);
  }

  /// Sem visita ativa, quem marca dentro de um talhão já cadastrado não
  /// precisa digitar produtor, fazenda, cidade, talhão nem área.
  static String? _naoVazio(String? v) {
    final t = v?.trim();
    return t == null || t.isEmpty ? null : t;
  }

  static Future<ActiveVisitContext?> _contextoDoTalhao(
    WidgetRef ref,
    LatLng position,
  ) async {
    try {
      final talhao = ref.read(drawingControllerProvider).findTalhaoAt(position);
      final clienteId = talhao?.properties.clienteId?.trim();
      if (talhao == null || clienteId == null || clienteId.isEmpty) {
        return null;
      }
      final cliente = await ref.read(clientLookupProvider).findById(clienteId);
      final fazendaId = talhao.properties.fazendaId?.trim();
      final fazenda = fazendaId == null || fazendaId.isEmpty
          ? null
          : await ref.read(iFarmLookupProvider).findById(fazendaId);
      return ActiveVisitContext(
        sessionId: 'talhao:${talhao.id}',
        clientId: clienteId,
        clientName: cliente?.name,
        farmId: fazenda?.id,
        farmName: fazenda?.name,
        fieldId: talhao.id,
        fieldName: talhao.properties.nome,
        fieldAreaHa: talhao.properties.areaHa,
        city: _naoVazio(fazenda?.city) ?? _naoVazio(cliente?.city),
        state: _naoVazio(fazenda?.state),
        crop: _naoVazio(talhao.properties.cultura),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<ActiveVisitContext?> _loadActiveVisitContext(
    WidgetRef ref, {
    LatLng? position,
  }) async {
    try {
      final visit = await ref
          .read(activeVisitContextLookupProvider)
          .getActiveContext();
      if (visit != null) return visit;
    } catch (_) {
      // Sem visita ativa — tenta contexto da propriedade do produtor.
    }

    final role = ref.read(currentUserRoleProvider);
    if (!role.isProdutor) {
      return position == null ? null : _contextoDoTalhao(ref, position);
    }

    try {
      return await ProducerCreateContextResolver.asVisitContext(
        ref.read(producerPropertyGatewayProvider),
        preferredFarmId: ref.read(producerMapSelectedFarmIdProvider),
        preferredFieldId: ref.read(producerMapSelectedFieldIdProvider),
      );
    } catch (_) {
      return null;
    }
  }

  static bool isSessionOrRlsError(Object? error) {
    if (error == null) return false;
    if (isPlanoSessionOrRlsError(error)) return true;
    if (error is StateError &&
        error.message.contains('Usuario nao autenticado')) {
      return true;
    }
    final text = error.toString().toLowerCase();
    return text.contains('jwt') ||
        text.contains('not authenticated') ||
        text.contains('invalid claim');
  }

  static bool isNetworkError(Object? error, {bool? isOnline}) {
    if (isOnline == false) return true;
    return isTransientNetworkPublishError(error);
  }

  static void _showPlanoLookupError(
    ScaffoldMessengerState messenger,
    WidgetRef ref,
    Object error, {
    bool savedAsDraft = false,
    bool draftSaveFailed = false,
  }) {
    final draftSuffix = savedAsDraft
        ? ' Case salvo como rascunho em Relatórios → Marketing.'
        : draftSaveFailed
        ? ' Não foi possível salvar o rascunho. Tente novamente.'
        : '';
    if (error is PlanoCacheUnavailableException) {
      _showSnackBar(
        messenger: messenger,
        message: '${error.toString()}$draftSuffix',
        backgroundColor: Colors.orange,
        icon: Icons.wifi_off,
        actionLabel: 'Tentar novamente',
        onAction: () {
          ref.invalidate(planoAtivoProvider);
        },
      );
      return;
    }

    final isOnline = ref.read(connectivityStateProvider).valueOrNull;
    if (isSessionOrRlsError(error)) {
      _showSnackBar(
        messenger: messenger,
        message: 'Sessão expirada. Entre novamente para publicar.$draftSuffix',
        backgroundColor: Colors.red,
        icon: Icons.lock_outline,
        actionLabel: 'Entrar',
        onAction: () {
          final host = messenger.context;
          if (host.mounted) host.go('/login');
        },
      );
      return;
    }

    if (isNetworkError(error, isOnline: isOnline)) {
      _showSnackBar(
        messenger: messenger,
        message:
            'Sem conexão. Não foi possível verificar seu plano.$draftSuffix',
        backgroundColor: Colors.orange,
        icon: Icons.wifi_off,
        actionLabel: 'Tentar novamente',
        onAction: () {
          ref.invalidate(planoAtivoProvider);
        },
      );
      return;
    }

    _showSnackBar(
      messenger: messenger,
      message:
          'Não foi possível verificar seu plano. Tente novamente.$draftSuffix',
      backgroundColor: Colors.orange,
      icon: Icons.error_outline,
      actionLabel: 'Tentar novamente',
      onAction: () {
        ref.invalidate(planoAtivoProvider);
      },
    );
  }

  static void _showPublishOutcome({
    required ScaffoldMessengerState messenger,
    required WidgetRef ref,
    required PublishOutcome outcome,
    required MarketingCase caseToRetry,
    bool sucessoSoNoMapaDoAutor = false,
  }) {
    if (outcome.isSuccess) {
      HapticFeedback.heavyImpact();
      _showSnackBar(
        messenger: messenger,
        message: sucessoSoNoMapaDoAutor
            ? 'Case criado. Ele fica só no seu mapa.'
            : 'Case publicado com sucesso! 📈',
        backgroundColor: const Color(0xFF34C759),
        icon: Icons.check_circle,
      );
      return;
    }

    final error = outcome.error;

    if (outcome.savedForOfflineSync) {
      _showSnackBar(
        messenger: messenger,
        message: 'Sem conexão — case salvo localmente e será sincronizado.',
        backgroundColor: Colors.orange,
        icon: Icons.cloud_off,
      );
      return;
    }

    if (isSessionOrRlsError(error)) {
      _showSnackBar(
        messenger: messenger,
        message: 'Sessão expirada. Entre novamente para publicar.',
        backgroundColor: Colors.red,
        icon: Icons.lock_outline,
        actionLabel: 'Entrar',
        onAction: () {
          final host = messenger.context;
          if (host.mounted) host.go('/login');
        },
      );
      return;
    }

    if (outcome.revertedToDraft) {
      _showSnackBar(
        messenger: messenger,
        message:
            'Não foi possível publicar o case. Salvo como rascunho em Relatórios → Marketing.',
        backgroundColor: Colors.orange,
        icon: Icons.error_outline,
      );
      return;
    }

    _showSnackBar(
      messenger: messenger,
      message: 'Não foi possível publicar o case. Tente novamente.',
      backgroundColor: Colors.orange,
      icon: Icons.error_outline,
      actionLabel: 'Tentar novamente',
      onAction: () {
        unawaited(
          _publishFromMap(
            messenger: messenger,
            ref: ref,
            newCase: caseToRetry,
            sucessoSoNoMapaDoAutor: sucessoSoNoMapaDoAutor,
          ),
        );
      },
    );
  }

  static void _showSnackBar({
    required ScaffoldMessengerState messenger,
    required String message,
    required Color backgroundColor,
    required IconData icon,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
        action: actionLabel != null && onAction != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: Colors.white,
                onPressed: onAction,
              )
            : null,
      ),
    );
  }
}
