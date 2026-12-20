import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/state/hidden_occurrence_categories_state.dart';

void main() {
  late PreferencesService prefs;

  setUp(() async {
    LocalSessionIdentity.resetForTesting();
    SharedPreferences.setMockInitialValues({});
    prefs = PreferencesService(await SharedPreferences.getInstance());
  });
  tearDown(LocalSessionIdentity.resetForTesting);

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    c.listen(hiddenOccurrenceCategoriesProvider, (_, _) {});
    return c;
  }

  test('padrão vazio deixa todas as categorias visíveis', () {
    LocalSessionIdentity.remember('user-a');
    expect(container().read(hiddenOccurrenceCategoriesProvider), isEmpty);
  });

  test('a escolha continua depois de reabrir', () {
    LocalSessionIdentity.remember('user-a');
    container()
        .read(hiddenOccurrenceCategoriesProvider.notifier)
        .hide('doenca');

    final reopened = container();
    expect(reopened.read(hiddenOccurrenceCategoriesProvider), {'doenca'});
    expect(
      reopened
          .read(hiddenOccurrenceCategoriesProvider.notifier)
          .isHidden('doenca'),
      isTrue,
    );

    reopened.read(hiddenOccurrenceCategoriesProvider.notifier).show('doenca');
    expect(container().read(hiddenOccurrenceCategoriesProvider), isEmpty);
  });

  test('a escolha de um usuário não passa para outro', () {
    LocalSessionIdentity.remember('user-a');
    container().read(hiddenOccurrenceCategoriesProvider.notifier).hide('agua');

    LocalSessionIdentity.remember('user-b');
    expect(container().read(hiddenOccurrenceCategoriesProvider), isEmpty);
  });

  test('hide aceita alias e grava a chave canônica', () {
    LocalSessionIdentity.remember('user-a');
    final notifier = container().read(
      hiddenOccurrenceCategoriesProvider.notifier,
    );
    notifier.hide('amostraSolo');
    notifier.hide('nutrientes');
    expect(container().read(hiddenOccurrenceCategoriesProvider), {
      'amostra_solo',
      'nutricional',
    });
  });

  test('showAll devolve todas as categorias', () {
    LocalSessionIdentity.remember('user-a');
    final c = container();
    c.read(hiddenOccurrenceCategoriesProvider.notifier).hide('plantio');
    c.read(hiddenOccurrenceCategoriesProvider.notifier).hide('nodulos');
    c.read(hiddenOccurrenceCategoriesProvider.notifier).showAll();
    expect(c.read(hiddenOccurrenceCategoriesProvider), isEmpty);
  });

  test('falha de prefs deixa nada oculto', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(hiddenOccurrenceCategoriesProvider), isEmpty);
  });

  test('valor desconhecido não entra no conjunto oculto', () {
    LocalSessionIdentity.remember('user-a');
    container()
        .read(hiddenOccurrenceCategoriesProvider.notifier)
        .hide('categoria_inventada');
    expect(container().read(hiddenOccurrenceCategoriesProvider), isEmpty);
  });
}
