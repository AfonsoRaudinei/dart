import 'package:flutter/material.dart';

import '../../../../../core/design/agro_glyphs.dart';
import '../../../../../core/design/map_pin_appearance.dart';
import '../../domain/occurrence.dart';

/// Ícone de uma categoria de ocorrência, no estilo escolhido pelo usuário.
///
/// Usado no pino do mapa, na grade de categorias e na prévia em Configurações.
class OccurrenceCategoryIcon extends StatelessWidget {
  const OccurrenceCategoryIcon({
    super.key,
    required this.category,
    required this.size,
    required this.color,
  });

  /// Valor persistido (aceita os apelidos de [OccurrenceCategory.fromString]).
  final String? category;

  /// Tamanho do ícone "Atuais"; os outros estilos se ajustam a ele.
  final double size;

  final Color color;

  @override
  Widget build(BuildContext context) {
    final known = _knownCategory(category);
    if (known == null) {
      // icone-acao: categoria desconhecida, o pino mostra só o local
      return Icon(Icons.place_outlined, size: size, color: color);
    }
    switch (MapPinAppearance.styleOf(context)) {
      case MapPinIconStyle.campo:
        return AgroGlyphIcon(
          glyph: _glyph(known),
          size: size * 1.28,
          color: color,
        );
      case MapPinIconStyle.siglas:
        return Text(
          _initials(known),
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: color,
            fontSize: size * 0.86,
            fontWeight: FontWeight.w800,
            height: 1,
            letterSpacing: -0.2,
          ),
        );
      case MapPinIconStyle.atual:
        return Icon(_materialIcon(known), size: size, color: color);
    }
  }

  static OccurrenceCategory? _knownCategory(String? value) {
    if (value == null) return null;
    final parsed = OccurrenceCategory.fromString(value);
    // fromString devolve doença para texto desconhecido.
    final unknown =
        parsed == OccurrenceCategory.doenca &&
        !const {'doenca', 'doença'}.contains(value.toLowerCase());
    return unknown ? null : parsed;
  }

  static AgroGlyph _glyph(OccurrenceCategory category) => switch (category) {
    OccurrenceCategory.doenca => AgroGlyph.doenca,
    OccurrenceCategory.insetos => AgroGlyph.insetos,
    OccurrenceCategory.daninhas => AgroGlyph.daninhas,
    OccurrenceCategory.nutricional => AgroGlyph.nutrientes,
    OccurrenceCategory.agua => AgroGlyph.agua,
    OccurrenceCategory.amostraSolo => AgroGlyph.amostraSolo,
    OccurrenceCategory.plantio => AgroGlyph.plantio,
    OccurrenceCategory.nodulos => AgroGlyph.nodulos,
    OccurrenceCategory.areaVisitada => AgroGlyph.areaVisitada,
  };

  static String _initials(OccurrenceCategory category) => switch (category) {
    OccurrenceCategory.doenca => 'Do',
    OccurrenceCategory.insetos => 'In',
    OccurrenceCategory.daninhas => 'Er',
    OccurrenceCategory.nutricional => 'Nu',
    OccurrenceCategory.agua => 'Ág',
    OccurrenceCategory.amostraSolo => 'So',
    OccurrenceCategory.plantio => 'Pl',
    OccurrenceCategory.nodulos => 'Nó',
    OccurrenceCategory.areaVisitada => 'Vi',
  };

  // Estilo "Atuais": os ícones de antes, mantidos por escolha do usuário.
  static IconData _materialIcon(OccurrenceCategory category) =>
      switch (category) {
        OccurrenceCategory.doenca => Icons.coronavirus_outlined,
        OccurrenceCategory.insetos => Icons.bug_report_outlined,
        OccurrenceCategory.daninhas => Icons.grass_outlined,
        OccurrenceCategory.nutricional => Icons.science_outlined,
        OccurrenceCategory.agua => Icons.water_drop_outlined,
        OccurrenceCategory.amostraSolo => Icons.biotech_outlined,
        OccurrenceCategory.plantio => Icons.agriculture_outlined,
        OccurrenceCategory.nodulos => Icons.eco_outlined,
        OccurrenceCategory.areaVisitada => Icons.place_outlined,
      };
}
