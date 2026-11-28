import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/infra/report_writer_adapter.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/models/relatorio_status.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/models/relatorio_tecnico.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/models/visit_session_snapshot.dart';

void main() {
  final created = DateTime.utc(2026, 6, 12, 8);

  RelatorioTecnico emptyReport({
    DateTime? periodStart,
    DateTime? periodEnd,
    List<OcorrenciaSnapshot> ocorrencias = const [],
  }) {
    final start = periodStart ?? created;
    return RelatorioTecnico(
      id: 'rel-1',
      visitSessionId: 'session-1',
      clientId: 'client-1',
      agronomistId: 'agro-1',
      farmName: 'Terra Viva',
      periodStart: start,
      periodEnd: periodEnd ?? start,
      status: RelatorioStatus.publicado,
      syncStatus: RelatorioSyncStatus.synced,
      createdAt: created,
      updatedAt: created,
      ocorrencias: ocorrencias,
    );
  }

  const occurrence = OccurrenceSummary(
    id: 'occ-1',
    type: 'doenca',
    description: 'Ferrugem',
  );

  test('relatório vazio sem duração leva a ocorrência do cliente', () {
    final filled = fillEmptyReport(
      report: emptyReport(),
      occurrences: const [occurrence],
      now: DateTime.utc(2026, 6, 13),
    );

    expect(filled?.ocorrencias.single.descricao, 'Ferrugem');
    expect(filled?.syncStatus, RelatorioSyncStatus.pending_sync);
    expect(filled?.id, 'rel-1');
  });

  test('relatório que já tem ocorrência não é reescrito', () {
    final filled = fillEmptyReport(
      report: emptyReport(
        ocorrencias: [
          OcorrenciaSnapshot(
            id: 'occ-0',
            tipo: 'Info',
            descricao: 'Já estava',
            registradaEm: created,
          ),
        ],
      ),
      occurrences: const [occurrence],
      now: DateTime.utc(2026, 6, 13),
    );

    expect(filled, isNull);
  });

  test('ocorrência fora da janela da visita não entra', () {
    final filled = fillEmptyReport(
      report: emptyReport(
        periodStart: DateTime.utc(2026, 6, 12, 8),
        periodEnd: DateTime.utc(2026, 6, 12, 18),
      ),
      occurrences: [
        OccurrenceSummary(
          id: 'occ-far',
          type: 'Info',
          description: 'Outro mês',
          registradaEm: DateTime.utc(2026, 1, 1),
        ),
      ],
      now: DateTime.utc(2026, 6, 13),
    );

    expect(filled, isNull);
  });
}
