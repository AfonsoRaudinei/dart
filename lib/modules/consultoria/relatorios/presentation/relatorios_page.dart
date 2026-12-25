import 'dart:async';
import 'dart:io';
import 'package:soloforte_app/ui/components/premium/premium_page_title.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/ui/sheets/sheet_client_search_field.dart';
import '../../../../core/contracts/i_client_lookup.dart';
import '../../../../core/contracts/i_client_lookup_provider.dart';
import '../../../../core/contracts/i_farm_lookup.dart';
import '../../../../core/contracts/i_farm_lookup_provider.dart';
import '../../../../core/contracts/i_field_lookup.dart';
import '../../../../core/contracts/i_field_lookup_provider.dart';
import '../../../../core/contracts/i_ndvi_series_lookup_provider.dart';
import '../../../../core/contracts/i_occurrence_read_provider.dart';
import '../../../../core/domain/field_evolution_series.dart';
import '../../../../core/access/producer_create_context_resolver.dart';
import '../../../../core/contracts/i_occurrence_access_reader_provider.dart';
import '../../../../core/contracts/i_producer_property_gateway_provider.dart';
import '../../../../core/contracts/i_visit_session_lookup_provider.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/design/sf_icons.dart';
import '../../../../core/html_templates/combinado_html_renderer.dart';
import '../../../../core/html_templates/html_report_viewer.dart';
import '../../../../core/html_templates/ocorrencia_html_renderer.dart';
import '../../../../core/html_templates/propriedade_html_renderer.dart';
import '../../../../core/html_templates/relatorio_html_renderer.dart';
import '../../../../core/html_templates/report_export_service.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/session/user_role.dart';
import '../../../../core/state/hidden_occurrences_state.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../quick_photo/data/quick_photo_repository.dart';
import '../../quick_photo/domain/quick_photo_record.dart';
import '../../quick_photo/presentation/providers/quick_photo_list_provider.dart';
import '../../quick_photo/presentation/quick_photo_flow.dart';
import '../domain/combined_week.dart';
import '../infra/consultoria_report_export_data.dart';
import '../infra/evolution_chapter_html.dart';
import '../infra/evolution_report_data.dart';
import '../infra/occurrence_report_html_builder.dart';
import '../infra/relatorio_visit_html_builder.dart';
import '../models/relatorio_combinado.dart';
import '../models/relatorio_status.dart';
import '../models/relatorio_tecnico.dart';
import '../providers/relatorio_combinado_providers.dart';
import '../providers/relatorio_providers.dart' as tech;
import 'combined_week_filter.dart';
import 'relatorios_occurrence_location_resolver.dart';
import '../../../settings/domain/entities/user_profile.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../../settings/presentation/providers/user_profile_provider.dart';

// Ocorrências — mesmo bounded context (consultoria/)
import '../../occurrences/presentation/occurrence_form_apply.dart';
import '../../occurrences/domain/occurrence_visibility.dart';
import '../../occurrences/presentation/controllers/occurrence_controller.dart';
import '../../occurrences/presentation/widgets/occurrence_creation_sheet.dart';
import '../../occurrences/presentation/widgets/occurrence_photo_gallery.dart';
import '../../occurrences/domain/occurrence_photo_paths.dart';
// hide SyncStatus para evitar conflito com o enum de relatorio.dart
import '../../occurrences/domain/occurrence.dart' hide SyncStatus;
import '../../occurrences/domain/occurrence_pin_report.dart';
import '../../occurrences/domain/occurrence_plantio_history.dart';
import '../../occurrences/domain/occurrence_andamento.dart';
import '../../occurrences/presentation/widgets/occurrence_filters.dart';
import '../../../../core/contracts/marketing_case_reports_list_provider.dart';
import '../../../../core/contracts/i_marketing_case_reports_lookup_provider.dart';
import '../../../../core/contracts/marketing_case_report_snapshot.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';
import 'package:soloforte_app/core/utils/user_facing_error.dart';

part 'relatorios_producer_helpers.dart';
part 'relatorios_generated_reports.dart';
part 'relatorios_marketing_reports.dart';
part 'relatorios_consolidated_reports.dart';
part 'relatorios_combined_composer.dart';
part 'relatorios_combined_event_details.dart';
part 'relatorios_evolution_chapters.dart';
part 'relatorios_shared_widgets.dart';
part 'relatorios_visit_photos_section.dart';
part 'relatorios_report_visuals.dart';
part 'relatorios_occurrence_filters.dart';
part 'relatorios_hidden_occurrences.dart';

String? _relatoriosRouteClienteId(BuildContext context) {
  return GoRouter.maybeOf(context)?.state.uri.queryParameters['clienteId'];
}

final _relatoriosTecnicosListProvider =
    FutureProvider.autoDispose<List<RelatorioTecnico>>((ref) async {
      final role = ref.watch(currentUserRoleProvider);
      final repo = ref.watch(tech.relatorioRepositoryProvider);
      if (!role.isProdutor) {
        return repo.getAll();
      }
      final authorized = await ref.watch(linkedReportClientIdsProvider.future);
      return repo.getVisibleForAuthorizedClients(authorized);
    });

/// `clients.id` da propriedade própria do produtor. Falha → sem id (não inventa).
final _relatoriosProducerOwnClientIdProvider =
    FutureProvider.autoDispose<String?>((ref) async {
      try {
        final summary = await ProducerCreateContextResolver.asClientSummary(
          ref.read(producerPropertyGatewayProvider),
        );
        final id = summary?.id.trim() ?? '';
        return id.isEmpty ? null : id;
      } catch (_) {
        return null;
      }
    });

class _RelatoriosProducerScope {
  const _RelatoriosProducerScope({
    required this.isProdutor,
    required this.allowedReady,
    required this.allowedClientIds,
  });

  final bool isProdutor;
  final bool allowedReady;
  final Set<String> allowedClientIds;
}

/// Consultor e papel desconhecido não filtram. Produtor usa o vínculo já resolvido.
_RelatoriosProducerScope _watchRelatoriosProducerScope(WidgetRef ref) {
  final isProdutor = ref.watch(currentUserRoleProvider).isProdutor;
  if (!isProdutor) {
    return const _RelatoriosProducerScope(
      isProdutor: false,
      allowedReady: true,
      allowedClientIds: <String>{},
    );
  }

  final authorized = ref.watch(occurrenceShareClientIdsProvider);
  final own = ref.watch(_relatoriosProducerOwnClientIdProvider);
  final resolved = resolveProducerAllowedClients(
    authorizedHasValue: authorized.hasValue,
    authorizedHasError: authorized.hasError,
    authorizedIds: authorized.valueOrNull ?? const <String>{},
    ownHasValue: own.hasValue,
    ownHasError: own.hasError,
    ownClientId: own.valueOrNull,
  );
  return _RelatoriosProducerScope(
    isProdutor: true,
    allowedReady: resolved.ready,
    allowedClientIds: resolved.ids,
  );
}

List<Occurrence> _scopeRelatoriosOccurrences(
  _RelatoriosProducerScope scope,
  List<Occurrence> rows,
) {
  return scopeRowsToAllowedClients(
    isProdutor: scope.isProdutor,
    allowedReady: scope.allowedReady,
    allowedClientIds: scope.allowedClientIds,
    rows: rows,
    clientIdOf: (occurrence) => occurrence.clientId,
  );
}

class _ReportBrandingContext {
  final String? brandName;
  final String? logoPath;
  final String consultantName;
  final String? consultantRole;

  const _ReportBrandingContext({
    required this.brandName,
    required this.logoPath,
    required this.consultantName,
    required this.consultantRole,
  });
}

Future<_ReportBrandingContext> _resolveReportBrandingContext(
  WidgetRef? ref, {
  required String fallbackConsultantName,
  String? fallbackConsultantRole,
}) async {
  if (ref == null) {
    return _ReportBrandingContext(
      brandName: null,
      logoPath: null,
      consultantName: fallbackConsultantName,
      consultantRole: fallbackConsultantRole,
    );
  }

  await ref.read(reportBrandingProvider.notifier).refreshRemote();
  final branding = ref.read(reportBrandingProvider);
  UserProfile? profile;
  try {
    profile = await ref.read(currentUserProfileProvider.future);
  } catch (_) {
    profile = null;
  }

  final consultantName = (profile?.fullName?.trim().isNotEmpty ?? false)
      ? profile!.fullName!.trim()
      : fallbackConsultantName;
  final consultantRole = (profile?.role?.trim().isNotEmpty ?? false)
      ? profile!.role!.trim()
      : fallbackConsultantRole;

  return _ReportBrandingContext(
    brandName: branding.brandName,
    logoPath: branding.logoPath,
    consultantName: consultantName,
    consultantRole: consultantRole,
  );
}

/// Tela de Relatórios — Premium iOS com segmentos tipados.
///
/// Segmentos: Visitas | Ocorrências | Marketing | Consolidados
/// (Mídia oculta 17/08/2026 — reativar com o relatório HTML de marketing)
/// Consultor abre em Visitas; produtor não vê aba Visitas (abre em Ocorrências).
/// Marketing = publicações/cases (ADR-050).
class RelatoriosScreen extends ConsumerStatefulWidget {
  const RelatoriosScreen({super.key});

  @override
  ConsumerState<RelatoriosScreen> createState() => _RelatoriosScreenState();
}

class _RelatoriosScreenState extends ConsumerState<RelatoriosScreen> {
  static final _dateFormat = DateFormat('dd/MM/yyyy', 'pt_BR');
  _RelatoriosSegment _segment = _RelatoriosSegment.visitas;
  String? _selectedProducerClientId;

  @override
  void initState() {
    super.initState();
    if (ref.read(currentUserRoleProvider).isProdutor) {
      _segment = _RelatoriosSegment.ocorrencias;
    }
  }

  void _selectSegment(_RelatoriosSegment value) {
    if (_segment == value) return;
    HapticFeedback.selectionClick();
    setState(() => _segment = value);
  }

  void _selectProducer(String clientId) {
    if (_selectedProducerClientId == clientId) return;
    setState(() => _selectedProducerClientId = clientId);
  }

  @override
  Widget build(BuildContext context) {
    final isProdutor = ref.watch(currentUserRoleProvider).isProdutor;
    ref.listen(currentUserRoleProvider, (previous, next) {
      if (!next.isProdutor || _segment != _RelatoriosSegment.visitas) return;
      setState(() => _segment = _RelatoriosSegment.ocorrencias);
    });

    return ColoredBox(
      color: context.premiumBackground,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PremiumPageTitle('Relatórios'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: _RelatoriosSegmentBar(
                selected: _segment,
                onSelected: _selectSegment,
                hideVisitas: isProdutor,
              ),
            ),
            Expanded(child: _buildSegmentBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentBody() {
    switch (_segment) {
      case _RelatoriosSegment.visitas:
        return _RelatoriosSection(
          dateFormat: _dateFormat,
          selectedProducerClientId: _selectedProducerClientId,
          onProducerSelected: _selectProducer,
        );
      case _RelatoriosSegment.ocorrencias:
        return _OccurrenciasSection(
          dateFormat: _dateFormat,
          selectedProducerClientId: _selectedProducerClientId,
          onProducerSelected: _selectProducer,
        );
      case _RelatoriosSegment.gerados:
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _MarketingCasesReportsSection(
              dateFormat: _dateFormat,
              selectedProducerClientId: _selectedProducerClientId,
              onProducerSelected: _selectProducer,
            ),
            const SizedBox(height: kFabSafeArea),
          ],
        );
      case _RelatoriosSegment.consolidados:
        return _ConsolidatedReportsSection(
          dateFormat: _dateFormat,
          selectedProducerClientId: _selectedProducerClientId,
          onProducerSelected: _selectProducer,
        );
      case _RelatoriosSegment.midia:
        return _VisitPhotosSection(dateFormat: _dateFormat);
    }
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// SEÇÃO — Relatórios de Visita
// ══════════════════════════════════════════════════════════════════════════════

class _RelatoriosSection extends ConsumerWidget {
  final DateFormat dateFormat;
  final String? selectedProducerClientId;
  final ValueChanged<String> onProducerSelected;

  const _RelatoriosSection({
    required this.dateFormat,
    required this.selectedProducerClientId,
    required this.onProducerSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relatoriosAsync = ref.watch(_relatoriosTecnicosListProvider);

    return relatoriosAsync.when(
      data: (list) {
        final producerCounts = _producerCountsFromIds(
          list.map((r) => r.clientId),
        );
        final producerIds = producerCounts.keys.toList()..sort();
        final effectiveClientId = resolveRelatoriosProducerClientId(
          selectedClientId: selectedProducerClientId,
          routeClientId: _relatoriosRouteClienteId(context),
          producerIds: producerIds,
        );
        final visible = producerIds.isEmpty
            ? list
            : effectiveClientId == null && producerIds.length > 1
            ? const <RelatorioTecnico>[]
            : list
                  .where((relatorio) => relatorio.clientId == effectiveClientId)
                  .toList();
        if (list.isEmpty) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _InsetGroupHeader(title: 'Relatórios de Visita', count: 0),
              _PremiumEmptyState(
                message: 'Nenhuma visita ainda. Inicie a primeira pelo mapa.',
                ctaLabel: 'Abrir mapa',
                onCta: () => context.go(AppRoutes.map),
              ),
              const SizedBox(height: kFabSafeArea),
            ],
          );
        }
        final needsProducerPick =
            producerIds.length > 1 && effectiveClientId == null;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _InsetGroupHeader(
              title: 'Relatórios de Visita',
              count: visible.length,
            ),
            _relatoriosProducerSelectorBlock(
              context: context,
              producerIds: producerIds,
              itemCounts: producerCounts,
              effectiveClientId: effectiveClientId,
              onSelected: onProducerSelected,
            ),
            if (needsProducerPick)
              const _PremiumEmptyState(message: 'Escolha o produtor.')
            else if (visible.isEmpty)
              _PremiumEmptyState(
                message: 'Nenhuma visita para este produtor.',
                ctaLabel: 'Abrir mapa',
                onCta: () => context.go(AppRoutes.map),
              )
            else
              ...visible.map(
                (relatorio) => _RelatorioCard(
                  relatorio: relatorio,
                  dateFormat: dateFormat,
                ),
              ),
            const SizedBox(height: kFabSafeArea),
          ],
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: _SectionLoading(title: 'Relatórios de Visita'),
      ),
      error: (e, stack) {
        AppLogger.error(
          'relatoriosListProvider ERROR',
          tag: 'RelatoriosScreen',
          error: e,
          stackTrace: stack,
        );
        return Padding(
          padding: const EdgeInsets.all(16),
          child: _SectionError(
            title: 'Relatórios de Visita',
            onRetry: () => ref.invalidate(_relatoriosTecnicosListProvider),
          ),
        );
      },
    );
  }
}

class _RelatorioCard extends ConsumerStatefulWidget {
  final RelatorioTecnico relatorio;
  final DateFormat dateFormat;

  const _RelatorioCard({required this.relatorio, required this.dateFormat});

  @override
  ConsumerState<_RelatorioCard> createState() => _RelatorioCardState();
}

class _RelatorioCardState extends ConsumerState<_RelatorioCard> {
  @override
  Widget build(BuildContext context) {
    final relatorio = widget.relatorio;
    final statusLabel = _statusLabel(relatorio.status);
    final statusColor = _statusColor(relatorio.status);
    final title = relatorio.title?.isNotEmpty == true
        ? relatorio.title!
        : relatorio.farmName;

    return _AsyncDataCard(
      eyebrow: 'Visita técnica',
      title: title,
      subtitle: title == relatorio.farmName ? null : relatorio.farmName,
      date: widget.dateFormat.format(relatorio.createdAt.toLocal()),
      statusLabel: statusLabel,
      statusColor: statusColor,
      onTapAsync: () async {
        await context.push(AppRoutes.reportDetail(relatorio.id));
      },
    );
  }

  String _statusLabel(RelatorioStatus status) {
    switch (status) {
      case RelatorioStatus.pendente_revisao:
        return 'Rascunho';
      case RelatorioStatus.publicado:
        return 'Publicado';
      case RelatorioStatus.arquivado:
        return 'Arquivado';
    }
  }

  Color _statusColor(RelatorioStatus status) {
    switch (status) {
      case RelatorioStatus.publicado:
        return context.themeAccent;
      case RelatorioStatus.arquivado:
        return Colors.grey;
      case RelatorioStatus.pendente_revisao:
        return context.premiumWarning;
    }
  }
}

String? _occurrencePinCardSubtitle(
  Occurrence occurrence, {
  String? clientName,
  required int pinRegistroCount,
}) {
  final base = _occurrenceCardSubtitle(occurrence, clientName: clientName);
  final label = occurrenceReportCountLabel(occurrence, pinRegistroCount);
  if (label.isEmpty) return base;
  if (base == null || base.isEmpty) return label;
  return '$base · $label';
}

class _OccurrenciaCard extends ConsumerStatefulWidget {
  final Occurrence occurrence;
  final DateFormat dateFormat;
  final int pinRegistroCount;

  const _OccurrenciaCard({
    required this.occurrence,
    required this.dateFormat,
    this.pinRegistroCount = 1,
  });

  @override
  ConsumerState<_OccurrenciaCard> createState() => _OccurrenciaCardState();
}

class _OccurrenciaCardState extends ConsumerState<_OccurrenciaCard> {
  HtmlReportViewerActions _occurrenceViewerActions(
    ProviderContainer container,
  ) {
    final occurrence = widget.occurrence;
    final repository = container.read(occurrenceRepositoryProvider);
    final lat = occurrence.lat;
    final lng = occurrence.long;
    final hasLocation =
        lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        !(lat == 0 && lng == 0);

    final onViewLocation = hasLocation
        ? (BuildContext viewerContext) async {
            container
                .read(hiddenOccurrencesProvider.notifier)
                .show(occurrence.id);
            Navigator.of(viewerContext).pop();
            viewerContext.go(
              '${AppRoutes.map}?modo=foco&lat=${lat.toStringAsFixed(6)}'
              '&lng=${lng.toStringAsFixed(6)}',
            );
          }
        : null;

    if (!OccurrenceVisibility.isEditableByCurrentUser(
      occurrence,
      LocalSessionIdentity.resolveUserId(),
    )) {
      return HtmlReportViewerActions(onViewLocation: onViewLocation);
    }

    return HtmlReportViewerActions(
      onEdit: (viewerContext) async {
        Navigator.of(viewerContext).pop();
        await _showEditSheet(viewerContext, container, occurrence);
      },
      onViewLocation: onViewLocation,
      onConfirm: occurrence.status != 'confirmed'
          ? (viewerContext) async {
              final saved = await updateLiveOccurrence(
                repository,
                occurrence,
                (live) => live.copyWith(status: 'confirmed'),
              );
              if (!saved) {
                if (viewerContext.mounted) {
                  ScaffoldMessenger.maybeOf(viewerContext)?.showSnackBar(
                    const SnackBar(content: Text(kOccurrenceDeletedMessage)),
                  );
                }
                return false;
              }
              container.invalidate(occurrencesListProvider);
              return true;
            }
          : null,
      confirmDialogTitle: 'Confirmar ocorrência?',
      confirmDialogMessage: 'Marcar esta ocorrência como confirmada?',
      onDelete: (viewerContext) async {
        await repository.softDeleteOccurrence(occurrence.id);
        container.invalidate(occurrencesListProvider);
        return true;
      },
      deleteDialogTitle: 'Excluir ocorrência?',
      deleteDialogMessage: 'A ocorrência será ocultada e marcada para sync.',
    );
  }

  Future<void> _openHtml(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final bodyBuilder = ref.read(htmlReportViewerBodyBuilderProvider);
    final occurrence = widget.occurrence;
    try {
      final html = await _buildHtml(ref, occurrence);
      if (!context.mounted) return;
      final clientName = await _occurrenceClienteNome(ref, occurrence.clientId);
      final location = await resolveOccurrenceLocationNames(
        clientId: occurrence.clientId,
        lat: occurrence.lat,
        lng: occurrence.long,
        visitSessionId: occurrence.visitSessionId,
        fieldId: occurrence.fieldId,
        farmLookup: _tryReadContract(() => ref.read(iFarmLookupProvider)),
        fieldLookup: _tryReadContract(() => ref.read(iFieldLookupProvider)),
        visitSessionLookup: _tryReadContract(
          () => ref.read(visitSessionLookupProvider),
        ),
      );
      final exportBaseName = ConsultoriaReportExportData.occurrenceFileBaseName(
        occurrence,
        clientName: clientName,
        farmName: location.fazenda,
      );
      if (!context.mounted) return;
      final whatsAppPhoneDigits = await _clientPhoneDigitsForWhatsApp(
        ref,
        occurrence.clientId,
      );
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => HtmlReportViewer(
            title: 'Ocorrência ${RelatorioHtmlRenderer.shortId(occurrence.id)}',
            htmlContent: html,
            fileBaseName: exportBaseName,
            jsonData: ConsultoriaReportExportData.occurrenceJson(occurrence),
            csvData: ConsultoriaReportExportData.occurrenceCsv(occurrence),
            bodyBuilder: bodyBuilder,
            whatsAppPhoneDigits: whatsAppPhoneDigits,
            enableWhatsAppShareLink: true,
            actions: _occurrenceViewerActions(container),
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              userFacingError(e, action: 'Erro ao abrir relatório'),
            ),
          ),
        );
      }
    }
  }

  Widget? _occurrenceCardLeading(Occurrence occurrence) {
    if (allPhotoPaths(occurrence).isEmpty) return null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: OccurrenceCoverThumbnail(
        occurrence: occurrence,
        width: 60,
        height: 80,
        fallback: Center(
          child: _relatoriosReportIconBadge(
            icon: _relatoriosOccurrenceCategoryIcon(occurrence.category),
            accent: _relatoriosOccurrenceCategoryColor(occurrence.category),
            size: 44,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final occurrence = widget.occurrence;
    final clientName = ref
        .watch(linkedClientNamesProvider)
        .valueOrNull?[occurrence.clientId];
    return _AsyncDataCard(
      leading: _occurrenceCardLeading(occurrence),
      eyebrow: 'Ocorrência',
      title: _occurrenceCardTitle(occurrence),
      subtitle: _occurrencePinCardSubtitle(
        occurrence,
        clientName: clientName,
        pinRegistroCount: widget.pinRegistroCount,
      ),
      date: widget.dateFormat.format(occurrence.createdAt.toLocal()),
      statusLabel: _occStatusLabel(occurrence.status),
      statusColor: _occStatusColor(occurrence.status),
      bar: (occurrence.category ?? '').trim().isEmpty
          ? null
          : _UrgencyBar(urgency: _occurrenceUrgencyLabel(occurrence.type)),
      trailing: occurrence.getCoordinates() == null
          ? null
          : _OccurrenceMapEyeButton(occurrenceId: occurrence.id),
      onTapAsync: () => _openHtml(context),
    );
  }

  Future<String> _buildHtml(WidgetRef ref, Occurrence occurrence) {
    return _buildOccurrenceReportHtml(ref, occurrence);
  }

  Future<void> _showEditSheet(
    BuildContext context,
    ProviderContainer container,
    Occurrence occurrence,
  ) {
    final repository = container.read(occurrenceRepositoryProvider);
    return showSoloForteSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.92,
        child: OccurrenceCreationSheet(
          latitude: occurrence.lat ?? 0,
          longitude: occurrence.long ?? 0,
          initialOccurrence: occurrence,
          onCancel: () => Navigator.of(sheetContext).pop(),
          onConfirm: (data) async {
            final saved = await updateLiveOccurrence(
              repository,
              occurrence,
              (live) => occurrenceWithFormData(live, data).copyWith(
                status: live.status,
                fieldId: live.fieldId ?? data.fieldId,
              ),
            );
            container.invalidate(occurrencesListProvider);
            if (!sheetContext.mounted) return;
            if (!saved) {
              ScaffoldMessenger.maybeOf(sheetContext)?.showSnackBar(
                const SnackBar(content: Text(kOccurrenceDeletedMessage)),
              );
            }
            Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  }

  String _occStatusLabel(String? status) {
    switch (status) {
      case 'confirmed':
        return 'Confirmada';
      case 'draft':
      default:
        return 'Rascunho';
    }
  }

  Color _occStatusColor(String? status) {
    return status == 'confirmed' ? context.themeAccent : context.premiumWarning;
  }
}

/// Contratos sem override (ex.: testes) lançam ao ler o provider.
T? _tryReadContract<T>(T Function() read) {
  try {
    return read();
  } catch (_) {
    return null;
  }
}

/// Dígitos do telefone do cliente, ou null se o contrato não resolver.
Future<String?> _clientPhoneDigitsForWhatsApp(
  WidgetRef ref,
  String? clientId,
) async {
  final id = clientId?.trim() ?? '';
  if (id.isEmpty) return null;
  final lookup = _tryReadContract(() => ref.read(clientLookupProvider));
  if (lookup == null) return null;
  try {
    final client = await lookup.findById(id);
    final phone = client?.phone?.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone != null && phone.isNotEmpty) return phone;
  } catch (_) {}
  return null;
}

/// Vazio quando o nome não resolve — o HTML não exibe o UUID cru.
Future<String> _occurrenceClienteNome(WidgetRef ref, String? clientId) async {
  final id = clientId?.trim() ?? '';
  if (id.isEmpty) return '';
  final lookup = _tryReadContract(() => ref.read(clientLookupProvider));
  if (lookup != null) {
    final name = await _resolveClienteNome(lookup, id);
    if (name.isNotEmpty && name != id) return name;
  }
  final linked = await ref.read(linkedClientNamesProvider.future);
  return linked[id]?.trim() ?? '';
}
