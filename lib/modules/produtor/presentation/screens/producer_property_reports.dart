part of 'producer_property_screen.dart';

List<Widget> _linkedReportTiles(ProducerLinkedClient client) {
  final reports = client.reports.isNotEmpty
      ? client.reports
      : [
          ProducerLinkedReport(
            id: 'vinculo-ocorrencias-${client.link.clientId}',
            title: 'Relatório das ocorrências',
            farmName: client.name,
            createdAt: client.occurrences.first.createdAt,
          ),
        ];
  return [
    for (final report in reports)
      _ReportTile(
        report: report,
        occurrences: occurrencesForLinkedReport(report, client.occurrences),
        clientName: client.name,
      ),
  ];
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({
    required this.report,
    required this.occurrences,
    required this.clientName,
  });

  final ProducerLinkedReport report;
  final List<ProducerLinkedOccurrence> occurrences;
  final String clientName;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.description_outlined),
      title: Text(report.title),
      subtitle: Text(report.farmName),
      trailing: occurrences.isEmpty
          ? null
          : const Icon(Icons.chevron_right, size: 18),
      dense: true,
      onTap: occurrences.isEmpty ? null : () => _open(context),
    );
  }

  Future<void> _open(BuildContext context) async {
    try {
      final html = await OcorrenciaHtmlRenderer.renderLista(
        ocorrencias: await linkedOccurrenceReportRowsWithPhotos(occurrences),
        clienteNome: clientName,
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userFacingError(
              error,
              action: 'Não foi possível abrir o relatório',
            ),
          ),
        ),
      );
    }
  }
}
