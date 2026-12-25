import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/contracts/i_client_lookup_provider.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/contracts/i_farm_lookup_provider.dart';
import '../../../../core/contracts/i_field_lookup_provider.dart';
import '../../../../core/contracts/i_occurrence_access_reader_provider.dart';
import '../../../../core/contracts/i_visit_session_lookup_provider.dart';
import '../../../../core/html_templates/html_report_viewer.dart';
import '../../../../core/html_templates/relatorio_html_renderer.dart';
import '../../../../core/html_templates/report_export_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/state/hidden_occurrences_state.dart';
import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../core/utils/share_position.dart';
import '../../../../core/utils/user_facing_error.dart';
import '../../relatorios/infra/consultoria_report_export_data.dart';
import '../../relatorios/infra/occurrence_report_html_builder.dart';
import '../../relatorios/presentation/relatorios_occurrence_location_resolver.dart';
import 'controllers/occurrence_controller.dart';
import '../domain/occurrence.dart';
import '../domain/occurrence_andamento.dart';
import '../domain/occurrence_visibility.dart';
import 'package:soloforte_app/core/ui/sheets/widgets/sheet_action_group.dart';
import 'occurrence_form_apply.dart';
import 'widgets/occurrence_creation_sheet.dart';

HtmlReportViewerActions occurrenceReportHtmlViewerActions(
  ProviderContainer container,
  Occurrence occurrence, {
  bool closeParentSheetOnAction = false,
  BuildContext? parentSheetContext,
  List<Occurrence> registros = const [],
}) {
  final repository = container.read(occurrenceRepositoryProvider);
  final editableRegistros = occurrenceReportEditableSteps(
    registros,
    LocalSessionIdentity.resolveUserId(),
  );
  final lat = occurrence.lat;
  final lng = occurrence.long;
  final hasLocation =
      lat != null &&
      lng != null &&
      lat.isFinite &&
      lng.isFinite &&
      !(lat == 0 && lng == 0);

  void popParentSheet() {
    if (!closeParentSheetOnAction || parentSheetContext == null) return;
    if (parentSheetContext.mounted) {
      Navigator.of(parentSheetContext).pop();
    }
  }

  void schedulePopParentSheetAfterViewer() {
    if (!closeParentSheetOnAction || parentSheetContext == null) return;
    final capturedContext = parentSheetContext;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (capturedContext.mounted) {
        Navigator.of(capturedContext).pop();
      }
    });
  }

  final onViewLocation = hasLocation
      ? (BuildContext viewerContext) async {
          container
              .read(hiddenOccurrencesProvider.notifier)
              .show(occurrence.id);
          Navigator.of(viewerContext).pop();
          if (closeParentSheetOnAction && parentSheetContext != null) {
            popParentSheet();
            if (parentSheetContext.mounted) {
              parentSheetContext.go(
                '${AppRoutes.map}?modo=foco&lat=${lat.toStringAsFixed(6)}'
                '&lng=${lng.toStringAsFixed(6)}',
              );
            }
          } else {
            viewerContext.go(
              '${AppRoutes.map}?modo=foco&lat=${lat.toStringAsFixed(6)}'
              '&lng=${lng.toStringAsFixed(6)}',
            );
          }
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
      var target = occurrence;
      if (editableRegistros.length >= 2) {
        final chosen = await _pickRegistroToEdit(
          viewerContext,
          editableRegistros,
        );
        if (chosen == null) return;
        target = chosen.occurrence;
      }
      if (!viewerContext.mounted) return;
      Navigator.of(viewerContext).pop();
      if (closeParentSheetOnAction && parentSheetContext != null) {
        final navigator = Navigator.of(parentSheetContext);
        final sheetHostContext = navigator.context;
        navigator.pop();
        if (!sheetHostContext.mounted) return;
        await _showOccurrenceEditSheet(sheetHostContext, container, target);
      } else {
        await _showOccurrenceEditSheet(viewerContext, container, target);
      }
    },
    onViewLocation: onViewLocation,
    onConfirm: occurrence.status != 'confirmed'
        ? (viewerContext) async {
            final saved = await updateLiveOccurrence(
              repository,
              occurrence,
              (live) => live.copyWith(
                status: 'confirmed',
                andamento:
                    live.andamento ?? OccurrenceAndamento.aberta.storageValue,
              ),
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
            schedulePopParentSheetAfterViewer();
            return true;
          }
        : null,
    confirmDialogTitle: 'Confirmar ocorrência?',
    confirmDialogMessage: 'Marcar esta ocorrência como confirmada?',
    onDelete: (viewerContext) async {
      await repository.softDeleteOccurrence(occurrence.id);
      container.invalidate(occurrencesListProvider);
      schedulePopParentSheetAfterViewer();
      return true;
    },
    deleteDialogTitle: 'Excluir ocorrência?',
    deleteDialogMessage: 'A ocorrência será ocultada e marcada para sync.',
  );
}

/// Registro do relatório que quem está logado pode editar.
typedef OccurrenceReportEditStep = ({int index, Occurrence occurrence});

/// Registros editáveis, com o número que têm no relatório.
List<OccurrenceReportEditStep> occurrenceReportEditableSteps(
  List<Occurrence> registros,
  String currentUserId,
) {
  return [
    for (var i = 0; i < registros.length; i++)
      if (OccurrenceVisibility.isEditableByCurrentUser(
        registros[i],
        currentUserId,
      ))
        (index: i, occurrence: registros[i]),
  ];
}

/// "Registro 1 · 16/12/2026 · Nódulos", igual ao título no relatório.
String occurrenceReportEditStepLabel(OccurrenceReportEditStep step) {
  final base = occurrenceReportStepLabel(step.occurrence, step.index);
  final categoria = _categoriaLabel(step.occurrence);
  return categoria.isEmpty ? base : '$base · $categoria';
}

String _categoriaLabel(Occurrence occurrence) {
  final raw = occurrence.categoriasJson;
  if (raw != null && raw.trim().isNotEmpty) {
    try {
      final list = jsonDecode(raw);
      if (list is List && list.isNotEmpty) {
        return list
            .map((c) => OccurrenceCategory.fromString(c.toString()).label)
            .join(' + ');
      }
    } catch (_) {
      // JSON legado inválido: usa a categoria simples.
    }
  }
  final category = occurrence.category?.trim() ?? '';
  if (category.isEmpty) return '';
  return OccurrenceCategory.fromString(category).label;
}

Future<OccurrenceReportEditStep?> _pickRegistroToEdit(
  BuildContext context,
  List<OccurrenceReportEditStep> steps,
) {
  return showSoloForteSheet<OccurrenceReportEditStep>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final v = SoloForteSheetVisuals.of(sheetContext);
      return SafeArea(
        top: false,
        child: Padding(
          // Dentro do SafeArea: só a folga do FAB global.
          padding: const EdgeInsets.fromLTRB(16, 4, 16, kFabSafeArea),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Qual registro você quer editar?',
                style: TextStyle(
                  color: v.titleColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Este relatório junta os registros deste pin.',
                style: TextStyle(color: v.subtitleColor, fontSize: 13),
              ),
              SheetActionGroup(
                padding: const EdgeInsets.only(top: 12),
                color: v.cardBackground,
                radius: v.cardRadius,
                children: [
                  for (final step in steps)
                    SheetActionRow(
                      label: occurrenceReportEditStepLabel(step),
                      chevron: true,
                      onTap: () => Navigator.of(sheetContext).pop(step),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _showOccurrenceEditSheet(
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

Future<({String clientName, OccurrenceLocationNames location})>
_occurrenceExportContext(WidgetRef ref, Occurrence occurrence) async {
  final clientName = await _occurrenceClienteNomeForExport(
    ref,
    occurrence.clientId,
  );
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
  return (clientName: clientName, location: location);
}

T? _tryReadContract<T>(T Function() read) {
  try {
    return read();
  } catch (_) {
    return null;
  }
}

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

Future<String> _occurrenceClienteNomeForExport(
  WidgetRef ref,
  String? clientId,
) async {
  final id = clientId?.trim() ?? '';
  if (id.isEmpty) return '';
  final lookup = _tryReadContract(() => ref.read(clientLookupProvider));
  if (lookup != null) {
    try {
      final client = await lookup.findById(id);
      final name = client?.name.trim();
      if (name != null && name.isNotEmpty) return name;
    } catch (_) {}
  }
  try {
    final linked = await ref.read(linkedClientNamesProvider.future);
    return linked[id]?.trim() ?? '';
  } catch (_) {
    return '';
  }
}

Future<void> openOccurrenceReportHtml(
  BuildContext context,
  WidgetRef ref,
  Occurrence occurrence, {
  bool closeParentSheetOnAction = false,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final bodyBuilder = ref.read(htmlReportViewerBodyBuilderProvider);
  try {
    final html = await buildOccurrenceReportHtml(ref, occurrence);
    if (!context.mounted) return;
    final registros = await occurrenceReportSteps(ref, occurrence);
    if (!context.mounted) return;
    final ctx = await _occurrenceExportContext(ref, occurrence);
    final exportBaseName = ConsultoriaReportExportData.occurrenceFileBaseName(
      occurrence,
      clientName: ctx.clientName,
      farmName: ctx.location.fazenda,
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
          actions: occurrenceReportHtmlViewerActions(
            container,
            occurrence,
            closeParentSheetOnAction: closeParentSheetOnAction,
            parentSheetContext: closeParentSheetOnAction ? context : null,
            registros: registros,
          ),
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(e, action: 'Erro ao abrir relatório')),
        ),
      );
    }
  }
}

Future<void> exportOccurrenceReportHtml(
  BuildContext context,
  WidgetRef ref,
  Occurrence occurrence,
) async {
  try {
    final shareOrigin = resolveSharePositionOrigin(context);
    final html = await buildOccurrenceReportHtml(ref, occurrence);
    if (!context.mounted) return;
    final ctx = await _occurrenceExportContext(ref, occurrence);
    await const ReportExportService().export(
      ReportExportFormat.html,
      ReportExportPayload(
        title: 'Ocorrência ${RelatorioHtmlRenderer.shortId(occurrence.id)}',
        html: html,
        fileBaseName: ConsultoriaReportExportData.occurrenceFileBaseName(
          occurrence,
          clientName: ctx.clientName,
          farmName: ctx.location.fazenda,
        ),
        json: ConsultoriaReportExportData.occurrenceJson(occurrence),
        csv: ConsultoriaReportExportData.occurrenceCsv(occurrence),
      ),
      sharePositionOrigin: shareOrigin,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Exportação iniciada.')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userFacingError(e, action: 'Erro ao exportar'))),
      );
    }
  }
}

/// Botão "Exportar localização" (área visitada). A ação vem do host do mapa
/// por callback — o módulo não importa `lib/ui/`.
class OccurrenceDetailExportLocationButton extends StatelessWidget {
  final Occurrence occurrence;
  final Future<void> Function(BuildContext context, Occurrence occurrence)
  onExportLocation;

  const OccurrenceDetailExportLocationButton({
    super.key,
    required this.occurrence,
    required this.onExportLocation,
  });

  static bool eligible(
    Occurrence occurrence,
    Future<void> Function(BuildContext, Occurrence)? onExportLocation,
  ) {
    return onExportLocation != null &&
        isAreaVisitadaCategory(occurrence.category) &&
        occurrence.getCoordinates() != null;
  }

  @override
  Widget build(BuildContext context) {
    return SheetActionRow(
      icon: Icons.ios_share_outlined,
      label: 'Exportar localização',
      onTap: () => onExportLocation(context, occurrence),
    );
  }
}

/// Botões Abrir relatório / Exportar HTML no sheet de detalhe.
///
/// Valem também para quem não registrou a ocorrência: ver e enviar é livre;
/// editar, confirmar e excluir ficam em [occurrenceReportHtmlViewerActions].
class OccurrenceDetailReportActionsRow extends ConsumerWidget {
  final Occurrence occurrence;
  final Color cardBg;
  final double cardRadius;
  final bool closeParentSheetOnAction;
  final Future<void> Function(BuildContext context, Occurrence occurrence)?
      onExportLocation;

  const OccurrenceDetailReportActionsRow({
    super.key,
    required this.occurrence,
    required this.cardBg,
    required this.cardRadius,
    this.closeParentSheetOnAction = true,
    this.onExportLocation,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showExportLocation = OccurrenceDetailExportLocationButton.eligible(
      occurrence,
      onExportLocation,
    );

    return SheetActionGroup(
      padding: const EdgeInsets.only(top: 12),
      color: cardBg,
      radius: cardRadius,
      children: [
        SheetActionRow(
          icon: Icons.description_outlined,
          label: 'Abrir relatório',
          chevron: true,
          onTap: () => openOccurrenceReportHtml(
            context,
            ref,
            occurrence,
            closeParentSheetOnAction: closeParentSheetOnAction,
          ),
        ),
        SheetActionRow(
          icon: Icons.ios_share_outlined,
          label: 'Exportar HTML',
          onTap: () => exportOccurrenceReportHtml(context, ref, occurrence),
        ),
        if (showExportLocation)
          SheetActionRow(
            icon: Icons.ios_share_outlined,
            label: 'Exportar localização',
            onTap: () => onExportLocation!(context, occurrence),
          ),
      ],
    );
  }
}
