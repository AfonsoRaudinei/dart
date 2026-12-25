import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/contracts/i_client_lookup.dart';
import '../../../../core/contracts/i_client_lookup_provider.dart';
import '../../../../core/contracts/i_farm_lookup_provider.dart';
import '../../../../core/contracts/i_field_lookup_provider.dart';
import '../../../../core/contracts/i_occurrence_access_reader_provider.dart';
import '../../../../core/contracts/i_visit_session_lookup_provider.dart';
import '../../../../core/html_templates/ocorrencia_html_renderer.dart';
import '../../../../core/html_templates/relatorio_html_renderer.dart';
import '../../../../core/contracts/i_field_lookup.dart';
import '../../occurrences/domain/occurrence.dart';
import '../../occurrences/domain/occurrence_pin_report.dart';
import '../../occurrences/domain/occurrence_plantio_history.dart';
import '../../occurrences/domain/occurrence_plantio_context.dart';
import '../../occurrences/data/occurrence_photo_download.dart';
import '../../occurrences/domain/occurrence_amostra_solo.dart';
import '../../occurrences/domain/occurrence_historico_talhao.dart';
import '../../occurrences/domain/occurrence_soy_age.dart' as soy_age;
import '../../occurrences/domain/occurrence_photo_paths.dart';
import '../../occurrences/presentation/controllers/occurrence_controller.dart';
import '../../occurrences/presentation/providers/occurrence_plantio_context_provider.dart';
import '../../../../core/domain/soy_phenology.dart';
import '../../relatorio_visita/data/image_storage_service.dart';
import '../presentation/relatorios_occurrence_location_resolver.dart';
import 'relatorio_visit_html_builder.dart';

T? _tryReadContract<T>(T Function() read) {
  try {
    return read();
  } catch (_) {
    return null;
  }
}

Future<String> _resolveClienteNome(
  IClientLookup lookup,
  String clientId,
) async {
  try {
    final client = await lookup.findById(clientId);
    final name = client?.name.trim();
    if (name != null && name.isNotEmpty) return name;
  } catch (_) {
    // Lookup indisponível em testes sem override.
  }
  return clientId;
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

Future<String> _historicoTalhaoLinha(
  WidgetRef ref,
  Occurrence occurrence,
) async {
  try {
    if (isHistoricoExcludedOccurrence(occurrence)) return '';
    if (occurrencePragaKey(occurrence) == null) return '';
    final clientId = occurrence.clientId?.trim() ?? '';
    if (clientId.isEmpty) return '';

    final fieldLookup = _tryReadContract(() => ref.read(iFieldLookupProvider));
    final fieldId = await _fieldIdFor(ref, occurrence);
    if (fieldId.isEmpty) return '';

    final repo = _tryReadContract(() => ref.read(occurrenceRepositoryProvider));
    if (repo == null) return '';
    final rows = await repo.getOccurrencesByClientId(clientId);
    return buildOccurrenceHistoricoTalhaoLinha(
          current: occurrence,
          candidates: rows,
          fieldId: fieldId,
          field: await _fieldForHistorico(fieldLookup, fieldId),
        ) ??
        '';
  } catch (_) {
    return '';
  }
}

Future<FieldSummary?> _fieldForHistorico(
  IFieldLookup? fieldLookup,
  String fieldId,
) async {
  if (fieldLookup == null) return null;
  try {
    return await fieldLookup.findById(fieldId);
  } catch (_) {
    return null;
  }
}

/// Talhão salvo na ocorrência ou, sem ele, o talhão onde o pin caiu.
Future<String> _fieldIdFor(WidgetRef ref, Occurrence occurrence) async {
  final own = occurrence.fieldId?.trim() ?? '';
  if (own.isNotEmpty) return own;
  return (await resolveFieldIdForOccurrence(
        clientId: occurrence.clientId,
        lat: occurrence.lat,
        lng: occurrence.long,
        visitSessionId: occurrence.visitSessionId,
        farmLookup: _tryReadContract(() => ref.read(iFarmLookupProvider)),
        fieldLookup: _tryReadContract(() => ref.read(iFieldLookupProvider)),
      ))?.trim() ??
      '';
}

/// Plantio do talhão na safra do registro, com os dados do próprio registro
/// por cima. É o mesmo que a edição mostra em "Dados do plantio" (ADR-059).
Future<OccurrencePlantioContext?> _plantioDoRegistro(
  WidgetRef ref,
  Occurrence occurrence, {
  String? fieldId,
}) async {
  if (isPlantioOccurrence(occurrence) ||
      isAreaVisitadaCategory(occurrence.category)) {
    return null;
  }
  try {
    final id = (fieldId ?? await _fieldIdFor(ref, occurrence)).trim();
    OccurrencePlantioContext? talhao;
    if (id.isNotEmpty) {
      final repo = _tryReadContract(
        () => ref.read(occurrenceRepositoryProvider),
      );
      talhao = resolvePlantioContext(
        fieldId: id,
        plantioOccurrences: repo == null
            ? const []
            : await repo.getPlantioOccurrencesByFieldId(id),
        talhao: await _talhaoSnapshot(id),
        referenceDate: occurrence.createdAt,
      );
    }
    final merged = mergeOccurrencePlantioContext(
      occurrence,
      talhao ?? OccurrencePlantioContext(fieldId: id),
    );
    return merged.isEmpty ? null : merged;
  } catch (_) {
    return null;
  }
}

/// Falha ao ler o talhão não derruba o plantio das ocorrências de Plantio.
Future<TalhaoPlantioSnapshot?> _talhaoSnapshot(String fieldId) async {
  try {
    return await loadTalhaoPlantioSnapshot(fieldId);
  } catch (_) {
    return null;
  }
}

EstadioData? _findEstadio(String? code) {
  final value = code?.trim() ?? '';
  if (value.isEmpty) return null;
  for (final estadio in kEstadios) {
    if (estadio.code == value) return estadio;
  }
  return null;
}

/// Registros que o relatório mostra como "Registro 1", "Registro 2"…
///
/// Vazio quando o relatório fala de uma ocorrência só.
Future<List<Occurrence>> occurrenceReportSteps(
  WidgetRef ref,
  Occurrence occurrence,
) async {
  final sequence = await _pinReportSequence(ref, occurrence);
  return _stepsShownInReport(sequence);
}

DateTime _stepDate(Occurrence step) =>
    isPlantioOccurrence(step) ? plantioReportStepDate(step) : step.createdAt;

/// Título do registro no relatório: "Registro 2 · 25/12/2026".
String occurrenceReportStepLabel(Occurrence step, int index) {
  final when = RelatorioHtmlRenderer.formatDate(_stepDate(step).toLocal());
  return when.isEmpty
      ? 'Registro ${index + 1}'
      : 'Registro ${index + 1} · $when';
}

List<Occurrence> _stepsShownInReport(List<Occurrence> sequence) {
  if (sequence.length < 2) return const [];
  if (isAreaVisitadaCategory(sequence.last.category)) return const [];
  return sequence;
}

Future<String> buildOccurrenceReportHtml(
  WidgetRef ref,
  Occurrence occurrence, {
  bool asFragment = false,
}) async {
  final sequence = _stepsShownInReport(
    await _pinReportSequence(ref, occurrence),
  );
  final head = sequence.isEmpty ? occurrence : sequence.last;
  final branding = await resolveReportBrandingContext(
    ref,
    fallbackConsultantName: 'Equipe técnica',
    fallbackConsultantRole: 'Consultoria',
  );

  if (sequence.isNotEmpty) {
    final pinFieldId = await _pinFieldId(ref, sequence);
    final sameSpot = _sameSpot(sequence);
    final pinPlantio = await _plantioDoRegistro(ref, head, fieldId: pinFieldId);
    final steps = StringBuffer();
    for (var i = 0; i < sequence.length; i++) {
      final step = sequence[i];
      final stepData = await _occurrenceReportData(
        ref,
        step,
        plantio: await _plantioDoRegistro(ref, step, fieldId: pinFieldId),
      );
      stepData['registro_no_pin'] = true;
      stepData['registro_titulo'] = RelatorioHtmlRenderer.escapeHtml(
        occurrenceReportStepLabel(step, i),
      );
      // O que é do pin todo fica uma vez só, na ficha do topo.
      if (sameSpot) {
        stepData['lat'] = null;
        stepData['long'] = null;
      }
      if (_sameText(stepData['cultivar'], pinPlantio?.cultivar)) {
        stepData['cultivar'] = null;
      }
      if (_sameText(stepData['data_plantio'], pinPlantio?.dataPlantio)) {
        stepData['data_plantio'] = null;
      }
      final fragment = await OcorrenciaHtmlRenderer.renderDetalhe(
        stepData,
        reportBrandName: branding.brandName,
        reportLogoPath: branding.logoPath,
        consultantName: branding.consultantName,
        consultantRole: branding.consultantRole,
        asFragment: true,
      );
      steps
        ..write('<article class="sf-chapter sf-registro">')
        ..write(fragment)
        ..write('</article>');
    }
    final data = await _occurrenceReportData(ref, head, plantio: pinPlantio);
    data['sequencia_pin'] = steps.toString();
    data['pin_ficha'] = _pinFichaHtml(pinPlantio, head, withLocation: sameSpot);
    data['categoria_label'] = {
      for (final step in sequence)
        OccurrenceCategory.fromString(step.category).label,
    }.join(' · ');
    data['periodo_label'] = _periodoLabel(sequence);
    // Urgência e data de criação são de cada registro, não do relatório.
    data['type'] = '';
    data['created_at'] = null;
    return OcorrenciaHtmlRenderer.renderDetalhe(
      data,
      reportBrandName: branding.brandName,
      reportLogoPath: branding.logoPath,
      consultantName: branding.consultantName,
      consultantRole: branding.consultantRole,
      asFragment: asFragment,
    );
  }

  final data = await _occurrenceReportData(
    ref,
    occurrence,
    plantio: await _plantioDoRegistro(ref, occurrence),
  );
  return OcorrenciaHtmlRenderer.renderDetalhe(
    data,
    reportBrandName: branding.brandName,
    reportLogoPath: branding.logoPath,
    consultantName: branding.consultantName,
    consultantRole: branding.consultantRole,
    asFragment: asFragment,
  );
}

/// Talhão do pin: o do registro mais novo que o tenha salvo.
Future<String> _pinFieldId(WidgetRef ref, List<Occurrence> sequence) async {
  for (final step in sequence.reversed) {
    final id = step.fieldId?.trim() ?? '';
    if (id.isNotEmpty) return id;
  }
  return _fieldIdFor(ref, sequence.last);
}

bool _sameSpot(List<Occurrence> sequence) {
  final first = sequence.first;
  final lat = first.lat;
  final lng = first.long;
  if (lat == null || lng == null) return false;
  return sequence.every(
    (o) =>
        o.lat != null &&
        o.long != null &&
        (o.lat! - lat).abs() < 1e-6 &&
        (o.long! - lng).abs() < 1e-6,
  );
}

bool _blank(Object? value) => value is! String || value.trim().isEmpty;

bool _sameText(Object? a, String? b) {
  final left = a is String ? a.trim() : '';
  return left.isNotEmpty && left == (b?.trim() ?? '');
}

/// "16/12/2026 a 25/12/2026"; um dia só quando todos são do mesmo dia.
String _periodoLabel(List<Occurrence> sequence) {
  final dates = sequence
      .map((s) => RelatorioHtmlRenderer.formatDate(_stepDate(s).toLocal()))
      .where((d) => d.isNotEmpty)
      .toList();
  if (dates.isEmpty) return '';
  return dates.first == dates.last
      ? dates.first
      : '${dates.first} a ${dates.last}';
}

/// Dados que valem para todos os registros do pin, uma vez só.
String _pinFichaHtml(
  OccurrencePlantioContext? plantio,
  Occurrence head, {
  required bool withLocation,
}) {
  String? date(String? iso) {
    final parsed = soy_age.parseOccurrenceIsoDate(iso);
    return parsed == null ? null : RelatorioHtmlRenderer.formatDate(parsed);
  }

  final culturaSafra = plantio?.cultura == null
      ? null
      : [plantio!.cultura, plantio.safra].whereType<String>().join(' · ');
  final plantioRows = <(String, String?)>[
    (plantio?.safra == null ? 'Cultura' : 'Cultura · Safra', culturaSafra),
    ('Cultivar', plantio?.cultivar),
    ('Plantio', date(plantio?.dataPlantio)),
    ('Emergência', date(plantio?.dataEmergencia)),
    ('Ciclo', soy_age.occurrenceCicloLabel(plantio?.cicloDias)),
  ].where((row) => row.$2?.trim().isNotEmpty == true).toList();

  final rows = StringBuffer();
  for (final (label, value) in plantioRows) {
    rows.write(_fichaRow(label, RelatorioHtmlRenderer.escapeHtml(value)));
  }
  final lat = head.lat;
  final lng = head.long;
  if (withLocation && lat != null && lng != null) {
    rows.write(
      _fichaRow(
        'Localização',
        RelatorioHtmlRenderer.mapLocationAnchor(lat, lng),
      ),
    );
  }
  if (rows.isEmpty) return '';
  final title = plantioRows.isEmpty ? 'Local' : 'Dados do plantio';
  return '<section class="sf-section">'
      '<h2 class="sf-section-title"><span class="sf-section-num"></span>'
      '$title</h2><div class="sf-sheet">$rows</div></section>';
}

String _fichaRow(String label, String valueHtml) =>
    '<div class="sf-row"><span class="sf-row-label">$label</span>'
    '<span class="sf-row-value">$valueHtml</span></div>';

Future<List<FieldSummary>> _plantioFields(WidgetRef ref) async {
  final lookup = _tryReadContract(() => ref.read(iFieldLookupProvider));
  if (lookup == null) return const [];
  try {
    return await lookup.listAll();
  } catch (_) {
    return const [];
  }
}

Future<List<Occurrence>> _pinReportSequence(
  WidgetRef ref,
  Occurrence occurrence,
) async {
  final repo = _tryReadContract(() => ref.read(occurrenceRepositoryProvider));
  if (repo == null) return occurrencePinReportSequence([occurrence]);
  try {
    if (isPlantioOccurrence(occurrence)) {
      final fields = await _plantioFields(ref);
      final anchor = enrichPlantioFieldIds([occurrence], fields).single;
      final plantioKey = plantioHistoryKey(anchor);
      if (plantioKey != null) {
        final clientId = anchor.clientId?.trim() ?? '';
        final rows = clientId.isEmpty
            ? await repo.getPlantioOccurrencesByFieldId(anchor.fieldId!)
            : await repo.getOccurrencesByClientId(clientId);
        final history = plantioHistorySequence(
          enrichPlantioFieldIds(rows, fields),
          anchor,
        );
        if (history.isNotEmpty) return history;
      }
    }
    final rows = await repo.getOccurrencesByGroupId(
      resolveOccurrenceGroupId(occurrence),
    );
    final sequence = occurrencePinReportSequence(rows);
    if (sequence.isEmpty) return occurrencePinReportSequence([occurrence]);
    return sequence;
  } catch (_) {
    return occurrencePinReportSequence([occurrence]);
  }
}

Future<Map<String, dynamic>> _occurrenceReportData(
  WidgetRef ref,
  Occurrence occurrence, {
  OccurrencePlantioContext? plantio,
}) async {
  // Ocorrência de outra conta: os arquivos podem ainda não estar aqui.
  if (occurrence.cachedByUserId != null) {
    await downloadPhotosOfOccurrence(occurrence);
  }
  final data = occurrence.toMap();
  final cover = coverPhotoPath(occurrence);
  data['foto_base64'] =
      await RelatorioHtmlRenderer.photoPathToBase64(cover) ?? '';
  if (occurrence.fotosCategoriasJson != null) {
    data['fotos_categorias_json'] = encodeFotosCategoriasJson(
      occurrence.fotosCategoriasJson,
      ImageStorageService().toStoredPath,
    );
  }
  if (cover != null) {
    data['photo_path'] = ImageStorageService().toStoredPath(cover);
  }
  data['audio_base64'] =
      await RelatorioHtmlRenderer.audioPathToBase64(occurrence.audioPath) ?? '';
  final audioSec = occurrence.audioDurationSec;
  if (audioSec != null && audioSec > 0) {
    data['audio_duration_label'] = 'Duração: ${audioSec}s';
  }
  data['cliente_nome'] = await _occurrenceClienteNome(ref, occurrence.clientId);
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
  data['fazenda_nome'] = location.fazenda;
  data['talhao_nome'] = location.talhao;
  data['historico_talhao_linha'] = await _historicoTalhaoLinha(ref, occurrence);
  // Sem cultivar/plantio próprios, valem os do talhão (como na edição).
  if (plantio != null) {
    if (_blank(data['cultivar'])) data['cultivar'] = plantio.cultivar;
    if (_blank(data['data_plantio'])) {
      data['data_plantio'] = plantio.dataPlantio;
    }
  }
  final estadio = _findEstadio(occurrence.estadioFenologico);
  // Idade da lavoura no dia do registro, não no dia em que o PDF é aberto.
  final estadioDisplay = soy_age.occurrenceEstadioDisplay(
    plantio == null
        ? occurrence
        : occurrence.copyWith(
            dataPlantio: plantio.dataPlantio,
            dataEmergencia: plantio.dataEmergencia,
          ),
    today: occurrence.createdAt.toLocal(),
    estadioLabel: estadio?.name,
  );
  if (estadio != null) {
    data['estadio_atencao'] = estadio.attention;
  }
  if (estadioDisplay.isNotEmpty) {
    data['estadio_fenologico'] = estadioDisplay;
    data['estadio_fenologico_label'] = estadioDisplay;
  }
  if (occurrenceIsAmostraSolo(occurrence)) {
    final tramite = OccurrenceAmostraTramite.fromStorage(
      occurrence.amostraTramite,
    );
    data['amostra_tramite_label'] = tramite?.label;
  }
  return data;
}
