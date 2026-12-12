import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/layout_constants.dart';
import '../../../core/geo/geo_json_polygon_geometry.dart';
import '../../../core/html_templates/html_report_viewer.dart';
import '../../../core/html_templates/ocorrencia_html_renderer.dart';
import '../../../core/session/local_session_identity.dart';
import '../../../core/state/map_state.dart';
import '../../../core/ui/field_geometry_export.dart';
import '../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../core/ui/talhao_map_preview.dart';
import '../../../core/utils/area_display_format.dart';
import '../../../core/utils/user_facing_error.dart';
import '../../../modules/consultoria/occurrences/domain/occurrence.dart';
import '../../../modules/consultoria/occurrences/presentation/widgets/occurrence_detail_sheet.dart';
import '../../../modules/produtor/data/producer_link_models.dart';
import '../../../modules/produtor/data/producer_linked_report.dart';
import '../map/widgets/isolated_marker_layers.dart';
import 'leave_shared_client.dart';
import 'shared_clients_section.dart';

/// Ficha do cliente compartilhado por outro consultor. Somente leitura: o que
/// se faz no mapa fica numa cópia neste aparelho. ADR-071.
class SharedClientDetailSheet extends ConsumerWidget {
  const SharedClientDetailSheet({
    super.key,
    required this.client,
    required this.hostContext,
  });

  final ProducerLinkedClient client;

  /// Tela da lista: navega para o mapa depois que a ficha fecha.
  final BuildContext hostContext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = SoloForteSheetVisuals.of(context);
    final share = client.link.share;
    final reports = linkedReportsToShow(client);
    final identification = <(String, String?)>[
      ('Telefone', client.phone),
      ('E-mail', client.email),
      ('CPF / CNPJ', client.document),
      ('Cidade', sharedClientLocation(client)),
    ].where((item) => item.$2?.trim().isNotEmpty == true).toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        // kFabSafeArea não inclui a faixa inferior do aparelho.
        kFabSafeArea + MediaQuery.viewPaddingOf(context).bottom + 8,
      ),
      children: [
        Text(
          client.name,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: visual.titleColor,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: SharedClientBadge(sharedBy: client.sharedBy),
        ),
        const SizedBox(height: 8),
        _muted(
          visual,
          'Você consulta os dados do dono. O que fizer no mapa fica só neste '
          'aparelho.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _leave(context, ref),
            child: const Text('Sair da lista'),
          ),
        ),
        _Section(
          title: 'Identificação',
          children: [
            if (identification.isEmpty)
              _muted(visual, 'O dono ainda não preencheu estes dados.'),
            for (final item in identification)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 100, child: _muted(visual, item.$1)),
                    Expanded(
                      child: Text(
                        item.$2!,
                        style: TextStyle(color: visual.titleColor),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (share.farms || share.fields)
          _Section(
            title: 'Fazendas e talhões (${_fieldCount()})',
            collapsible: true,
            children: [
              if (client.farms.isEmpty)
                _muted(
                  visual,
                  'Nenhuma fazenda chegou ainda. Toque em Sincronizar no menu.',
                ),
              for (final farm in client.farms) ..._farm(context, ref, farm),
            ],
          ),
        if (share.occurrences)
          _Section(
            title: 'Ocorrências (${client.occurrences.length})',
            collapsible: true,
            children: [
              if (client.occurrences.isEmpty)
                _muted(
                  visual,
                  client.occurrencesHeldByPlan
                      ? 'Nenhuma ocorrência por aqui. Confira a internet e toque '
                            'em Sincronizar no menu. Se continuar, pergunte a quem '
                            'compartilhou se o plano Bronze ou maior está ativo.'
                      : 'Nenhuma ocorrência chegou ainda. Peça a quem compartilhou '
                            'para tocar em Sincronizar no menu.',
                ),
              for (final occurrence in client.occurrences)
                _occurrence(context, visual, occurrence),
            ],
          ),
        if (share.reports)
          _Section(
            title: 'Relatórios (${reports.length})',
            collapsible: true,
            children: [
              if (reports.isEmpty) _muted(visual, 'Nenhum relatório liberado.'),
              for (final report in reports) _report(context, visual, report),
            ],
          ),
      ],
    );
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final leave = await confirmLeaveSharedClient(context);
    if (!leave || !context.mounted) return;
    final message = await leaveSharedClient(ref, client);
    if (!context.mounted) return;
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    Navigator.of(context).pop();
    if (!hostContext.mounted) return;
    ScaffoldMessenger.of(hostContext).showSnackBar(
      const SnackBar(content: Text('Este cliente saiu da sua lista.')),
    );
  }

  int _fieldCount() =>
      client.farms.fold(0, (total, farm) => total + farm.fields.length);

  Widget _muted(SoloForteSheetVisuals visual, String text) =>
      Text(text, style: TextStyle(fontSize: 13, color: visual.subtitleColor));

  List<Widget> _farm(
    BuildContext context,
    WidgetRef ref,
    ProducerLinkedFarm farm,
  ) {
    final visual = SoloForteSheetVisuals.of(context);
    final unit = ref.watch(areaDisplayUnitProvider);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(
          farm.name,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: visual.titleColor,
          ),
        ),
      ),
      if (farm.fields.isEmpty) _muted(visual, 'Nenhum talhão liberado.'),
      for (final field in farm.fields) _field(context, farm, field, unit),
    ];
  }

  Widget _field(
    BuildContext context,
    ProducerLinkedFarm farm,
    ProducerLinkedField field,
    AreaDisplayUnit unit,
  ) {
    final visual = SoloForteSheetVisuals.of(context);
    final vertices = geoJsonOuterRingVertices(field.geometryJson);
    if (vertices.length < 3) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(field.name, style: TextStyle(color: visual.titleColor)),
        subtitle: _muted(visual, formatAreaFromHectares(field.areaHa, unit)),
      );
    }
    void openOnMap({bool ndvi = false}) {
      final router = GoRouter.of(hostContext);
      Navigator.of(context).pop();
      router.go(
        linkedFieldMapLocation(
          fieldId: field.id,
          farmId: farm.id,
          clientId: client.link.clientId,
          ndvi: ndvi,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TalhaoMapPreviewWidget(
        vertices: vertices,
        boundsVertices: geoJsonVerticesForBounds(field.geometryJson),
        nome: field.name,
        areaHa: field.areaHa,
        onTap: openOnMap,
        showFieldNameOnMap: true,
        actions: [
          _action('NDVI', Icons.grass_outlined, () => openOnMap(ndvi: true)),
          _action('No mapa', Icons.map_outlined, openOnMap),
          _action(
            'Exportar',
            Icons.ios_share_outlined,
            () => exportFieldGeometries(
              context: context,
              documentName: field.name,
              items: [
                FarmGeometryExportItem(
                  name: field.name,
                  areaHa: field.areaHa,
                  geojson: field.geometryJson,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Ícone com o nome embaixo. A prévia do talhão tem fundo branco.
  Widget _action(String label, IconData icon, VoidCallback onPressed) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: label,
          icon: Icon(icon, size: 20),
          onPressed: onPressed,
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF4B5563)),
        ),
      ],
    );
  }

  Widget _occurrence(
    BuildContext context,
    SoloForteSheetVisuals visual,
    ProducerLinkedOccurrence occurrence,
  ) {
    final category = occurrence.category?.trim() ?? '';
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(occurrence.title, style: TextStyle(color: visual.titleColor)),
      subtitle: _muted(
        visual,
        [
          if (category.isNotEmpty)
            OccurrenceCategory.fromString(category).label,
          _date(occurrence.createdAt),
        ].join(' · '),
      ),
      trailing: Icon(Icons.chevron_right, color: visual.subtitleColor),
      onTap: () => OccurrenceDetailSheet.show(
        context,
        linkedOccurrenceForMap(
          occurrence,
          clientId: client.link.clientId,
          viewerId: LocalSessionIdentity.resolveUserId(),
        ),
      ),
    );
  }

  Widget _report(
    BuildContext context,
    SoloForteSheetVisuals visual,
    ProducerLinkedReport report,
  ) {
    final occurrences = occurrencesForLinkedReport(report, client.occurrences);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.description_outlined, color: visual.iconStroke),
      title: Text(report.title, style: TextStyle(color: visual.titleColor)),
      subtitle: _muted(visual, report.farmName),
      onTap: occurrences.isEmpty
          ? null
          : () => _openReport(context, report, occurrences),
    );
  }

  Future<void> _openReport(
    BuildContext context,
    ProducerLinkedReport report,
    List<ProducerLinkedOccurrence> occurrences,
  ) async {
    try {
      final html = await OcorrenciaHtmlRenderer.renderLista(
        ocorrencias: await linkedOccurrenceReportRowsWithPhotos(occurrences),
        clienteNome: client.name,
        dataVisita: report.createdAt,
      );
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HtmlReportViewer(
            title: report.title,
            htmlContent: html,
            fileBaseName: 'relatorio_${report.id}',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: Text(
            userFacingError(
              error,
              action: 'Não foi possível abrir o relatório',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
    }
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/${value.year}';
}

/// Cartão da ficha. Os recolhíveis começam fechados, para a ficha não virar
/// uma lista enorme; a contagem fica à vista no título.
class _Section extends StatefulWidget {
  const _Section({
    required this.title,
    required this.children,
    this.collapsible = false,
  });

  final String title;
  final List<Widget> children;
  final bool collapsible;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  late bool _expanded = !widget.collapsible;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    final title = Row(
      children: [
        Expanded(
          child: Text(
            widget.title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: visual.titleColor,
            ),
          ),
        ),
        if (widget.collapsible)
          Icon(
            _expanded ? Icons.expand_less : Icons.expand_more,
            color: visual.subtitleColor,
          ),
      ],
    );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: visual.cardBackground,
        borderRadius: BorderRadius.circular(visual.cardRadius),
        border: Border.all(color: visual.cardBorder),
        boxShadow: visual.cardShadows,
      ),
      // Material próprio: os itens tocáveis precisam dele sobre o cartão.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.collapsible)
              Semantics(
                button: true,
                expanded: _expanded,
                child: InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: title,
                ),
              )
            else
              title,
            if (_expanded) ...[const SizedBox(height: 10), ...widget.children],
          ],
        ),
      ),
    );
  }
}
