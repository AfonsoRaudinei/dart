import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/design/agro_glyphs.dart';
import 'package:soloforte_app/core/design/map_pin_appearance.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/state/map_pin_icon_style.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_category_icon.dart';

Future<void> _pump(
  WidgetTester tester,
  MapPinIconStyle style,
  String? category,
) {
  return tester.pumpWidget(
    MaterialApp(
      home: MapPinAppearance(
        style: style,
        child: OccurrenceCategoryIcon(
          category: category,
          size: 18,
          color: Colors.white,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('cada categoria tem desenho, sigla e ícone atual', (
    tester,
  ) async {
    final glyphs = <AgroGlyph>{};
    final initials = <String>{};
    // Valores como são gravados pela grade e pela área visitada.
    const persisted = [
      'doenca',
      'insetos',
      'ervas_daninhas',
      'nutrientes',
      'agua',
      'amostra_solo',
      'plantio',
      'nodulos',
      kOccurrenceAreaVisitadaCategory,
    ];
    expect(persisted, hasLength(OccurrenceCategory.values.length));

    for (final value in persisted) {

      await _pump(tester, MapPinIconStyle.campo, value);
      glyphs.add(
        tester.widget<AgroGlyphIcon>(find.byType(AgroGlyphIcon)).glyph,
      );
      expect(tester.takeException(), isNull);

      await _pump(tester, MapPinIconStyle.siglas, value);
      initials.add(tester.widget<Text>(find.byType(Text)).data!);

      await _pump(tester, MapPinIconStyle.atual, value);
      expect(find.byType(Icon), findsOneWidget);
    }

    expect(glyphs, hasLength(OccurrenceCategory.values.length));
    expect(initials, hasLength(OccurrenceCategory.values.length));
  });

  testWidgets('categoria desconhecida mostra o local, não doença', (
    tester,
  ) async {
    await _pump(tester, MapPinIconStyle.campo, 'qualquer');

    expect(find.byType(AgroGlyphIcon), findsNothing);
    expect(find.byIcon(Icons.place_outlined), findsOneWidget);
  });

  test('a escolha do estilo fica salva no aparelho', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesService(
      await SharedPreferences.getInstance(),
    );
    ProviderContainer container() => ProviderContainer(
      overrides: [preferencesServiceProvider.overrideWithValue(preferences)],
    );

    final first = container();
    addTearDown(first.dispose);
    expect(
      first.read(mapPinIconStylePreferenceProvider),
      MapPinIconStyle.campo,
    );
    first
        .read(mapPinIconStylePreferenceProvider.notifier)
        .select(MapPinIconStyle.siglas);

    final second = container();
    addTearDown(second.dispose);
    expect(
      second.read(mapPinIconStylePreferenceProvider),
      MapPinIconStyle.siglas,
    );
  });
}
