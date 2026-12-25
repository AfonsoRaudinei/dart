part of 'relatorios_page.dart';

/// Linhas de detalhe dos itens de "Combinar relatórios".
String _visitEventDetail(RelatorioTecnico report) {
  final title = (report.title?.trim().isNotEmpty == true)
      ? report.title!.trim()
      : report.farmName.trim();
  final parts = <String>[];
  final farm = report.farmName.trim();
  if (farm.isNotEmpty && farm != title) parts.add(farm);

  final talhaoNames = <String>[
    for (final talhao in report.talhoes)
      if (talhao.nomeTalhao.trim().isNotEmpty) talhao.nomeTalhao.trim(),
  ];
  if (talhaoNames.isNotEmpty) {
    final shown = talhaoNames.length <= 2
        ? talhaoNames.join(', ')
        : '${talhaoNames[0]}, ${talhaoNames[1]} +${talhaoNames.length - 2}';
    if (shown != title && !parts.contains(shown)) parts.add(shown);
  }

  final culturas = report.talhoes
      .map((talhao) => talhao.cultura?.trim() ?? '')
      .where((cultura) => cultura.isNotEmpty)
      .toSet();
  if (culturas.length == 1) {
    final cultura = culturas.first;
    if (cultura != title && !parts.contains(cultura)) parts.add(cultura);
  }
  return parts.join(' · ');
}

/// Linha de detalhe e o lugar (talhão, senão fazenda) da ocorrência.
/// Talhões visitados (até dois), senão a fazenda.
String _visitEventPlace(RelatorioTecnico report) {
  final names = [
    for (final talhao in report.talhoes)
      if (talhao.nomeTalhao.trim().isNotEmpty) talhao.nomeTalhao.trim(),
  ];
  if (names.isEmpty) return report.farmName.trim();
  return names.length <= 2
      ? names.join(', ')
      : '${names[0]}, ${names[1]} +${names.length - 2}';
}

Future<({String detail, String place})> _occurrenceEventDetail(
  WidgetRef ref,
  Occurrence occurrence,
) async {
  var fazenda = '';
  var talhao = '';
  try {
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
    fazenda = location.fazenda.trim();
    talhao = location.talhao.trim();
  } catch (_) {
    fazenda = '';
    talhao = '';
  }

  final parts = <String>[];
  if (fazenda.isEmpty && talhao.isEmpty) {
    final description = occurrence.description.trim();
    if (description.isNotEmpty) {
      parts.add(
        description.length > 80 ? description.substring(0, 80) : description,
      );
    }
  } else {
    if (fazenda.isNotEmpty) parts.add(fazenda);
    if (talhao.isNotEmpty && !parts.contains(talhao)) parts.add(talhao);
  }
  final cultivar = occurrence.cultivar?.trim() ?? '';
  if (cultivar.isNotEmpty && !parts.contains(cultivar)) parts.add(cultivar);
  final estadio = occurrence.estadioFenologico?.trim() ?? '';
  if (estadio.isNotEmpty && !parts.contains(estadio)) parts.add(estadio);

  final type = occurrence.type.trim();
  if (type.isNotEmpty) {
    final urgency = _occurrenceUrgencyLabel(type);
    final above =
        '${_occurrenceCardTitle(occurrence)} ${CombinadoHtmlRenderer.kindLabel('ocorrencia')}';
    if (!above.toLowerCase().contains(urgency.toLowerCase())) {
      final label = 'Urgência: $urgency';
      if (!parts.contains(label)) parts.add(label);
    }
  }
  return (
    detail: parts.join(' · '),
    place: talhao.isNotEmpty ? talhao : fazenda,
  );
}

String _marketingEventDetail(MarketingCaseReportSnapshot item) {
  final title = item.produtorFazenda.trim();
  final parts = <String>[];
  void add(String? raw) {
    final value = raw?.trim() ?? '';
    // "." ou "-" digitados no campo não são lugar nem produto.
    if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(value)) return;
    if (value == title || parts.contains(value)) return;
    parts.add(value);
  }

  add(item.produtoUtilizado);
  add(item.nomeTalhao);
  add(item.localizacaoTexto);
  return parts.join(' · ');
}
