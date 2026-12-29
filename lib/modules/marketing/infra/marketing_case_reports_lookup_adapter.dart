import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/i_client_lookup_provider.dart';
import '../../../core/contracts/i_marketing_case_reports_lookup.dart';
import '../../../core/contracts/marketing_case_report_snapshot.dart';
import '../../../core/contracts/i_occurrence_access_reader_provider.dart';
import '../../../core/html_templates/marketing_html_renderer.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/session/local_session_identity.dart';
import '../../../core/session/user_role.dart';
import '../../../core/ui/sheets/soloforte_sheet.dart';
import '../../planos/domain/entities/user_plan.dart';
import '../../planos/presentation/providers/plano_providers.dart';
import '../../settings/presentation/providers/user_profile_provider.dart';
import '../domain/entities/marketing_case.dart';
import '../domain/enums/marketing_case_status.dart';
import '../domain/marketing_case_visibility.dart';
import '../domain/marketing_visibility_policy.dart';
import '../presentation/providers/campo_teste_edicao_pedido.dart';
import '../presentation/providers/marketing_providers.dart';
import '../presentation/widgets/draft_saved_sheet.dart';
import '../presentation/widgets/edit_case_sheet.dart';

/// Provider interno — registrado em `main.dart` como override de
/// [marketingCaseReportsListProvider] em `core/contracts/`.
final marketingCaseReportsListImplProvider =
    Provider<AsyncValue<List<MarketingCaseReportSnapshot>>>((ref) {
      try {
        final casesAsync = ref.watch(marketingCasesProvider);
        final role = ref.watch(currentUserRoleProvider);
        final authorizedAsync = role.isProdutor
            ? ref.watch(authorizedClientIdsProvider)
            : const AsyncValue.data(<String>{});
        final currentUserId = LocalSessionIdentity.resolveUserId();

        return casesAsync.when(
          data: (cases) {
            final authorized = authorizedAsync.valueOrNull ?? const <String>{};
            final hideMapPins = ref
                .watch(planoAtivoProvider)
                .maybeWhen(
                  data: (plano) => plano.ocultaPinsMarketingNoMapa,
                  orElse: () => false,
                );
            final visible = cases
                .where((item) {
                  if (item.deletadoEm != null) return false;
                  if (!item.ativo) return false;
                  final isPublished =
                      item.status == MarketingCaseStatus.published;
                  final isDraft = item.status == MarketingCaseStatus.draft;
                  if (!isPublished && !isDraft) return false;
                  if (_casePrivadoDeOutroAutor(item, currentUserId)) {
                    return false;
                  }
                  if (MarketingCaseVisibility.isPublishedGoldOfAnotherAuthor(
                    item,
                    currentUserId,
                  )) {
                    return false;
                  }
                  if (!role.isProdutor) return true;
                  if (isDraft) return true;
                  return MarketingCaseVisibility.isVisibleInReports(
                    marketingCase: item,
                    currentUserId: currentUserId,
                    authorizedClientIds: authorized,
                  );
                })
                .map((item) => _toSnapshot(item, hideMapPins: hideMapPins))
                .toList();
            return AsyncData(visible);
          },
          loading: () => const AsyncLoading(),
          error: (e, st) => AsyncError(e, st),
        );
      } catch (e, st) {
        return AsyncError(e, st);
      }
    });

/// Case publicado só do autor (`liberado_em` nulo) não entra na lista de outra conta.
///
/// `ownerUserId` vazio permanece visível: rascunho local ainda pode não ter dono gravado.
bool _casePrivadoDeOutroAutor(MarketingCase item, String currentUserId) {
  if (item.status != MarketingCaseStatus.published) return false;
  if (item.liberadoEm != null) return false;
  final owner = item.ownerUserId?.trim() ?? '';
  if (owner.isEmpty) return false;
  return owner != currentUserId.trim();
}

bool _editavelPeloUsuarioAtual(MarketingCase item) {
  return MarketingCaseVisibility.isEditableByCurrentUser(
    item,
    LocalSessionIdentity.resolveUserId(),
  );
}

MarketingCase? _caseById(List<MarketingCase> cases, String id) {
  for (final item in cases) {
    if (item.id == id) return item;
  }
  return null;
}

MarketingCaseReportSnapshot _toSnapshot(
  MarketingCase item, {
  required bool hideMapPins,
}) {
  final isPublished = item.status == MarketingCaseStatus.published;
  return MarketingCaseReportSnapshot(
    id: item.id,
    tipo: item.tipo.toValue(),
    tipoLabel: _marketingTypeLabel(item),
    produtorFazenda: item.produtorFazenda,
    statusValue: item.status.toValue(),
    criadoEm: item.criadoEm,
    lat: item.lat,
    lng: item.lng,
    nomeVendedor: item.nomeVendedor,
    clientId: item.clientId,
    ownerUserId: item.ownerUserId,
    pinOcultoNoMapa: isPublished && hideMapPins,
    produtoUtilizado: item.produtoUtilizado,
    localizacaoTexto: item.localizacaoTexto,
    nomeTalhao: item.nomeTalhao,
  );
}

String _marketingTypeLabel(MarketingCase item) {
  switch (item.tipo.toValue()) {
    case 'antes_depois':
      return 'Antes/Depois';
    case 'avaliacao':
      return 'Avaliação';
    case 'resultado':
    default:
      return 'Resultado';
  }
}

class MarketingCaseReportsLookupAdapter implements IMarketingCaseReportsLookup {
  MarketingCaseReportsLookupAdapter(this._ref);

  final Ref _ref;

  @override
  Future<void> deleteCase(String id) async {
    final item = _caseById(
      _ref.read(marketingCasesProvider).valueOrNull ?? const [],
      id,
    );
    if (item == null || !_editavelPeloUsuarioAtual(item)) return;
    await _ref.read(marketingCasesProvider.notifier).deleteCase(id);
  }

  @override
  Future<bool> publishDraftCase(BuildContext context, String caseId) async {
    final cases = _ref.read(marketingCasesProvider).valueOrNull ?? [];
    final draft = cases.cast<MarketingCase?>().firstWhere(
      (c) => c?.id == caseId,
      orElse: () => null,
    );
    if (draft == null || draft.status != MarketingCaseStatus.draft) {
      return false;
    }
    if (!_editavelPeloUsuarioAtual(draft)) return false;

    UserPlan? plano = _ref.read(planoAtivoProvider).valueOrNull;
    var skipPlanLimit = false;

    if (plano == null) {
      try {
        plano = await _ref.read(planoAtivoProvider.future);
      } catch (_) {
        skipPlanLimit = true;
      }
    }

    if (!skipPlanLimit && plano != null && !plano.isAdmin) {
      final metal = draft.visibilidade.name;
      final limite = plano.cotaPublicacaoPorMetal(metal);
      if (marketingPublishBlockedByPlan(
        plano: plano,
        cases: cases,
        publishingCaseId: caseId,
        visibilidade: draft.visibilidade,
      )) {
        if (!context.mounted) return false;
        final planoLabel = plano.plano.label;
        final metalLabel = metal.toUpperCase();
        final semPlanoPago = MarketingVisibilityPolicy.seletorTotalmenteTravado(
          plano,
        );
        final String snackMessage;
        final String sheetMessage;
        if (limite <= 0 && semPlanoPago) {
          snackMessage =
              'Sem plano pago o case fica só no seu mapa. '
              'Publicar para outros usuários exige plano pago.';
          sheetMessage = snackMessage;
        } else if (limite <= 0) {
          snackMessage =
              'Seu plano não permite cases $metalLabel'
              ' (plano $planoLabel). '
              'Mantenha como Não gerado ou ajuste o metal.';
          sheetMessage =
              'Seu plano não tem cota para o metal $metalLabel. '
              'Mantenha este case como Não gerado em Relatórios → Marketing.';
        } else {
          snackMessage =
              'Limite de $limite cases $metalLabel publicados'
              ' no plano $planoLabel. '
              'Mantenha como Não gerado ou exclua um case publicado.';
          sheetMessage =
              'Você já tem $limite case(s) $metalLabel publicado(s). '
              'Mantenha como Não gerado ou exclua um case publicado '
              'desse metal para liberar espaço.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(snackMessage),
            duration: const Duration(seconds: 5),
          ),
        );
        await DraftSavedSheet.show(
          context,
          title: 'Limite de publicações atingido',
          message: sheetMessage,
        );
        return false;
      }
    }

    final saved = await _ref
        .read(marketingCasesProvider.notifier)
        .publishDraft(draft);
    return saved != null;
  }

  @override
  Future<void> showEditSheet(BuildContext context, String caseId) async {
    final cases = _ref.read(marketingCasesProvider).valueOrNull ?? [];
    final item = cases.cast<MarketingCase?>().firstWhere(
      (c) => c?.id == caseId,
      orElse: () => null,
    );
    if (item == null || !_editavelPeloUsuarioAtual(item)) return;

    await showSoloForteSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (sheetContext) => EditCaseSheet(
        caso: item,
        onClose: () => Navigator.of(sheetContext).pop(),
        onDesenharCampoTeste: () {
          _ref
              .read(campoTesteEdicaoPedidoProvider.notifier)
              .state = CampoTesteEdicaoPedido(
            caseId: item.id,
            tipo: item.tipo,
            lat: item.lat,
            lng: item.lng,
          );
          Navigator.of(sheetContext).pop();
          // O contexto do visualizador já fechou; o router global não depende dele.
          _ref.read(routerProvider).go(AppRoutes.map);
        },
        onSalvar: (updatedCase) async {
          await _ref
              .read(marketingCasesProvider.notifier)
              .updateCase(updatedCase);
          if (!sheetContext.mounted) return;
          Navigator.of(sheetContext).pop();
        },
      ),
    );
  }

  @override
  Future<MarketingCaseReportExportBundle> buildExportBundle(
    String caseId, {
    required String? fallbackConsultantName,
    required String fallbackConsultantRole,
    String? reportBrandName,
    String? reportLogoPath,
    String? consultantName,
    String? consultantRole,
    bool asFragment = false,
  }) async {
    final cases = _ref.read(marketingCasesProvider).valueOrNull ?? [];
    final item = cases.firstWhere(
      (c) => c.id == caseId,
      orElse: () => throw StateError('MarketingCase não encontrado: $caseId'),
    );

    final resolvedConsultant = (consultantName?.trim().isNotEmpty ?? false)
        ? consultantName!.trim()
        : (fallbackConsultantName ?? 'Equipe técnica');
    final nomeDigitado = item.nomeVendedor?.trim() ?? '';
    final nomeVendedor = nomeDigitado.isNotEmpty
        ? nomeDigitado
        : resolvedConsultant;
    final resolvedRole = (consultantRole?.trim().isNotEmpty ?? false)
        ? consultantRole!.trim()
        : fallbackConsultantRole;
    final clienteNome = await _nomeClienteVinculado(item.clientId);

    final data = {
      ...item.toJson(),
      'avaliacoes': item.avaliacoes.map((bloco) => bloco.toJson()).toList(),
      'report_brand_name': reportBrandName,
      'report_logo_path': reportLogoPath,
      'nome_vendedor': nomeVendedor,
      'cargo_consultor': resolvedRole,
      if (clienteNome != null) 'cliente_nome': clienteNome,
    };
    final html = await MarketingHtmlRenderer.render(
      data,
      asFragment: asFragment,
    );

    return MarketingCaseReportExportBundle(
      title: 'Marketing ${item.produtorFazenda}',
      fileBaseName: 'marketing_${item.id}',
      html: html,
      json: {'tipo': 'marketing_case', 'case': data},
      csv: _marketingCaseCsv(item),
    );
  }

  /// Nome do cliente do seletor. Sem texto, sem id ou se o lookup falhar: null.
  Future<String?> _nomeClienteVinculado(String? clientId) async {
    final id = clientId?.trim() ?? '';
    if (id.isEmpty) return null;
    try {
      final nome =
          (await _ref.read(clientLookupProvider).findById(id))?.name.trim() ??
          '';
      return nome.isEmpty ? null : nome;
    } catch (_) {
      return null;
    }
  }
}

String _marketingCaseCsv(MarketingCase item) {
  final rows = <List<Object?>>[
    [
      'id',
      'tipo',
      'produtor_fazenda',
      'produto_utilizado',
      'status',
      'criado_em',
      'lat',
      'lng',
    ],
    [
      item.id,
      item.tipo.toValue(),
      item.produtorFazenda,
      item.produtoUtilizado,
      item.status.toValue(),
      item.criadoEm.toIso8601String(),
      item.lat,
      item.lng,
    ],
  ];
  return rows.map((row) => row.map(_escapeCsv).join(',')).join('\n');
}

String _escapeCsv(Object? value) {
  if (value == null) return '';
  final raw = value is DateTime ? value.toIso8601String() : value.toString();
  if (raw.contains(',') ||
      raw.contains('"') ||
      raw.contains('\n') ||
      raw.contains('\r')) {
    return '"${raw.replaceAll('"', '""')}"';
  }
  return raw;
}
