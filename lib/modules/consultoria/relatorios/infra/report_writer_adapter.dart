// lib/modules/consultoria/relatorios/infra/report_writer_adapter.dart
//
// Adapter autorizado: implementa IReportWriter usando generateRelatorioProvider.
// É a única ponte entre core/contracts/IReportWriter e consultoria/relatorios/.
//
// ADR-025 — DT-025-7
// NÃO importar este arquivo fora de consultoria/ ou da injeção de dependência.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/contracts/i_report_writer.dart';

import '../models/relatorio_status.dart';
import '../models/relatorio_tecnico.dart';
import '../models/visit_session_snapshot.dart';
import '../providers/relatorio_repository_provider.dart';
import '../use_cases/generate_relatorio_use_case.dart';

/// Implementação concreta de IReportWriter.
/// Converte VisitReportInput (core/) → VisitSessionSnapshot (consultoria/)
/// e delega para generateRelatorioProvider.
/// Requer Ref para acessar o provider family — registrado via overrideWith.
class ReportWriterAdapter implements IReportWriter {
  const ReportWriterAdapter(this._ref);

  final Ref _ref;

  @override
  Future<String> generateReport(VisitReportInput input) async {
    final repository = _ref.read(relatorioRepositoryProvider);
    final existing = await repository.findByVisitSessionId(input.sessionId);
    if (existing != null) {
      final filled = fillEmptyReport(
        report: existing,
        occurrences: input.occurrences,
        now: DateTime.now().toUtc(),
      );
      if (filled != null) await repository.update(filled);
      return existing.id;
    }

    final snapshot = _toSnapshot(input);
    final relatorio = await _ref.read(
      generateRelatorioProvider(snapshot).future,
    );
    return relatorio.id;
  }

  // ── Conversão VisitReportInput → VisitSessionSnapshot ─────────────────

  VisitSessionSnapshot _toSnapshot(VisitReportInput input) {
    return VisitSessionSnapshot(
      sessionId: input.sessionId,
      clientId: input.clientId,
      farmName: input.farmName,
      agronomistId: input.agronomistId,
      startedAt: input.startedAt,
      finishedAt: input.finishedAt,
      ocorrencias: input.occurrences.map(_toOcorrenciaSnapshot).toList(),
      talhoes: _buildTalhoes(input),
      fotos: input.fotos.map((photo) => photo.localPath).toList(),
    );
  }

  OcorrenciaSnapshot _toOcorrenciaSnapshot(OccurrenceSummary o) {
    return ocorrenciaSnapshotFromSummary(o);
  }

  List<TalhaoVisitado> _buildTalhoes(VisitReportInput input) {
    if (input.talhaoId == null) return const [];
    return [
      TalhaoVisitado(
        talhaoId: input.talhaoId!,
        nomeTalhao: input.talhaoName ?? input.talhaoId!,
      ),
    ];
  }
}

/// Relatório já gravado sem ocorrência passa a levar as que existem.
///
/// Um relatório com ocorrência não é reescrito. Período real (visita)
/// limita à janela da visita; período zerado (linha remota sem duração)
/// leva as ocorrências do cliente.
RelatorioTecnico? fillEmptyReport({
  required RelatorioTecnico report,
  required List<OccurrenceSummary> occurrences,
  required DateTime now,
}) {
  if (report.deletedAt != null) return null;
  if (report.ocorrencias.isNotEmpty || occurrences.isEmpty) return null;

  final selected = occurrencesForEmptyReport(
    occurrences: occurrences,
    periodStart: report.periodStart,
    periodEnd: report.periodEnd,
  );
  if (selected.isEmpty) return null;

  return report.copyWith(
    ocorrencias: selected.map(ocorrenciaSnapshotFromSummary).toList(),
    syncStatus: RelatorioSyncStatus.pending_sync,
    updatedAt: now,
  );
}

@visibleForTesting
List<OccurrenceSummary> occurrencesForEmptyReport({
  required List<OccurrenceSummary> occurrences,
  required DateTime periodStart,
  required DateTime periodEnd,
}) {
  final span = periodEnd.difference(periodStart).abs();
  if (span <= const Duration(minutes: 1)) return occurrences;
  final start = periodStart.subtract(const Duration(hours: 12));
  final end = periodEnd.add(const Duration(hours: 12));
  return [
    for (final occurrence in occurrences)
      if (_registeredInside(occurrence.registradaEm, start, end)) occurrence,
  ];
}

bool _registeredInside(DateTime? registeredAt, DateTime start, DateTime end) {
  if (registeredAt == null) return true;
  final at = registeredAt.toUtc();
  return !at.isBefore(start.toUtc()) && !at.isAfter(end.toUtc());
}

/// ADR-047 — campos ricos fluem do contrato; não inventar valores.
OcorrenciaSnapshot ocorrenciaSnapshotFromSummary(OccurrenceSummary o) {
  return OcorrenciaSnapshot(
    id: o.id,
    tipo: o.type,
    descricao: o.description,
    lat: o.lat,
    lng: o.lng,
    fotoPath: o.fotoPath,
    fotoPaths: o.fotoPaths,
    categoria: o.categoria,
    severity: o.severity,
    geometry: o.geometry,
    status: o.status,
    registradaEm: o.registradaEm ?? DateTime.now().toUtc(),
    cultivar: o.cultivar,
    estadioFenologico: o.estadioFenologico,
    tipoOcorrencia: o.tipoOcorrencia,
    recomendacoes: o.recomendacoes,
    recomendacaoAcao: o.recomendacaoAcao,
    recomendacaoDose: o.recomendacaoDose,
    recomendacaoQuando: o.recomendacaoQuando,
    metricasJson: o.metricasJson,
    nutrientesJson: o.nutrientesJson,
    categoriasJson: o.categoriasJson,
    notasCategoriasJson: o.notasCategoriasJson,
    fotosCategoriasJson: o.fotosCategoriasJson,
    amostraCodigo: o.amostraCodigo,
    amostraColetor: o.amostraColetor,
    amostraTramite: o.amostraTramite,
    amostraLaudoTexto: o.amostraLaudoTexto,
  );
}
