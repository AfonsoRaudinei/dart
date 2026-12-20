import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/ui/components/map/occurrence_category_map_filter.dart';

void main() {
  test('pino some só quando todas as categorias ativas estão ocultas', () {
    expect(
      occurrencePinHiddenByCategories(
        category: 'doenca',
        categoriasJson: '["doenca","insetos"]',
        hiddenCategories: {'doenca'},
      ),
      isFalse,
    );
    expect(
      occurrencePinHiddenByCategories(
        category: 'doenca',
        categoriasJson: '["doenca","insetos"]',
        hiddenCategories: {'doenca', 'insetos'},
      ),
      isTrue,
    );
  });

  test('JSON inválido cai na categoria principal', () {
    expect(
      occurrencePinHiddenByCategories(
        category: 'agua',
        categoriasJson: '{nao-e-lista',
        hiddenCategories: {'agua'},
      ),
      isTrue,
    );
    expect(
      occurrencePinHiddenByCategories(
        category: 'agua',
        categoriasJson: '{nao-e-lista',
        hiddenCategories: {'doenca'},
      ),
      isFalse,
    );
  });

  test('sem categoria parseável o pino permanece', () {
    expect(
      occurrencePinHiddenByCategories(
        category: null,
        categoriasJson: null,
        hiddenCategories: {'doenca'},
      ),
      isFalse,
    );
    expect(
      occurrencePinHiddenByCategories(
        category: 'desconhecida',
        categoriasJson: '["tambem_desconhecida"]',
        hiddenCategories: {'doenca'},
      ),
      isFalse,
    );
  });

  test('lista JSON vazia não some pelo filtro de categoria', () {
    expect(
      occurrencePinHiddenByCategories(
        category: 'doenca',
        categoriasJson: '[]',
        hiddenCategories: {'doenca'},
      ),
      isFalse,
    );
  });

  test('aceita nome do enum e chave de armazenamento', () {
    expect(
      parseOccurrenceMapCategories(
        category: 'amostra_solo',
        categoriasJson: '["amostraSolo","areaVisitada"]',
      ),
      {'amostra_solo', 'area_visitada'},
    );
    expect(
      occurrenceCategoryStorageKey(OccurrenceCategory.amostraSolo),
      'amostra_solo',
    );
    expect(
      occurrenceCategoryStorageKey(OccurrenceCategory.areaVisitada),
      'area_visitada',
    );
  });
}
