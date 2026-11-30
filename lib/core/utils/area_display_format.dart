import 'package:intl/intl.dart';

import '../domain/cultura_tipo.dart';
import '../state/map_state.dart';

/// Número no formato brasileiro com duas casas: `1.234,50`.
String formatDecimalBr(double value) =>
    NumberFormat('#,##0.00', 'pt_BR').format(value);

/// Área em hectares para a tela: `211,35 ha`.
String formatHectares(double areaHa) => '${formatDecimalBr(areaHa)} ha';

/// Área sem casas, com separador de milhar: `10.000`.
String _formatWholeBr(double value) =>
    NumberFormat('#,##0', 'pt_BR').format(value);

/// Formata área em hectares para exibição conforme [unit].
String formatAreaFromHectares(double areaHa, AreaDisplayUnit unit) {
  switch (unit) {
    case AreaDisplayUnit.hectare:
      return formatHectares(areaHa);
    case AreaDisplayUnit.squareMeter:
      return '${_formatWholeBr(areaHa * 10000)} m²';
    case AreaDisplayUnit.alqueire:
      return '${formatDecimalBr(areaHa / 4.84)} alq GO/MG';
  }
}

/// Sufixos curtos só para labels de polígono no mapa (menor largura no cull do flutter_map).
String _formatAreaShortForMapLabel(double areaHa, AreaDisplayUnit unit) {
  switch (unit) {
    case AreaDisplayUnit.hectare:
      return formatHectares(areaHa);
    case AreaDisplayUnit.squareMeter:
      return '${_formatWholeBr(areaHa * 10000)} m²';
    case AreaDisplayUnit.alqueire:
      return '${formatDecimalBr(areaHa / 4.84)} alq';
  }
}

String formatCulturaMaterialLine(String? cultura, String? material) {
  final crop = CulturaTipo.displayLabel(cultura);
  final seed = material?.trim() ?? '';
  if (crop.isEmpty) return seed;
  if (seed.isEmpty) return crop;
  return '$crop · $seed';
}

/// Label de polígono no mapa: nome, cultura/material e área conforme [prefs].
String buildTalhaoMapLabel(
  String name,
  double areaHa,
  AreaDisplayUnit unit, {
  TalhaoMapLabelPrefs prefs = const TalhaoMapLabelPrefs(),
  String? cultura,
  String? material,
}) {
  if (prefs.isHidden) return '';

  final lines = <String>[];
  final trimmedName = name.trim();
  if (prefs.showName && trimmedName.isNotEmpty) {
    lines.add(trimmedName);
  }
  if (prefs.showCultura) {
    final cropLine = formatCulturaMaterialLine(cultura, material);
    if (cropLine.isNotEmpty) lines.add(cropLine);
  }
  if (prefs.showArea && areaHa > 0) {
    lines.add(_formatAreaShortForMapLabel(areaHa, unit));
  }
  return lines.join('\n');
}
