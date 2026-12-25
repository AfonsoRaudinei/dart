// lib/modules/consultoria/occurrences/infra/occurrence_read_adapter.dart
//
// Adapter autorizado: implementa IOccurrenceRead usando OccurrenceRepository.
// É a única ponte entre core/contracts/IOccurrenceRead e consultoria/.
//
// ADR-024 — DT-023-3
// ADR-047 — mapeia campos agronômicos ricos
// NÃO importar este arquivo fora de consultoria/ ou da injeção de dependência.

import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import '../data/occurrence_repository.dart';
import '../domain/occurrence.dart';
import '../domain/occurrence_photo_paths.dart';

/// Implementação concreta de IOccurrenceRead.
/// Vive em consultoria/occurrences/infra/ — dona dos dados de ocorrência.
class OccurrenceReadAdapter implements IOccurrenceRead {
  const OccurrenceReadAdapter(this._repository);

  final OccurrenceRepository _repository;

  @override
  Future<List<OccurrenceSummary>> getBySessionId(String sessionId) async {
    final occurrences = await _repository.getOccurrencesBySession(sessionId);
    return occurrences.map(_toSummary).toList();
  }

  @override
  Future<List<OccurrenceSummary>> getByClientId(String clientId) async {
    final occurrences = await _repository.getOccurrencesByClientId(clientId);
    return occurrences.map(_toSummary).toList();
  }

  @override
  Future<List<OccurrenceSummary>> getAuthorizedBySessionId(
    String sessionId,
    Set<String> authorizedClientIds,
  ) async {
    final occurrences = await _repository.getAuthorizedBySession(
      sessionId,
      authorizedClientIds,
    );
    return occurrences.map(_toSummary).toList();
  }

  OccurrenceSummary _toSummary(Occurrence o) {
    return OccurrenceSummary(
      id: o.id,
      type: o.category ?? o.type,
      description: o.description,
      lat: o.lat,
      lng: o.long,
      fotoPath: coverPhotoPath(o),
      registradaEm: o.createdAt,
      fotoPaths: () {
        final paths = allPhotoPaths(o);
        return paths.isEmpty ? null : paths;
      }(),
      categoria: o.category,
      severity: null,
      geometry: o.geometry,
      status: o.status,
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
      fieldId: o.fieldId,
      groupId: resolveOccurrenceGroupId(o),
    );
  }
}
