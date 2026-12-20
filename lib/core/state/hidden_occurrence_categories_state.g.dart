// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'hidden_occurrence_categories_state.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$hiddenOccurrenceCategoriesHash() =>
    r'60a8d18cb69634243a098996daf316c576fb6821';

/// Categorias de ocorrência que a pessoa tirou do próprio mapa.
///
/// Preferência por usuário, só neste aparelho: não altera a ocorrência,
/// não sincroniza e não afeta lista, exportação ou relatórios.
///
/// Copied from [HiddenOccurrenceCategories].
@ProviderFor(HiddenOccurrenceCategories)
final hiddenOccurrenceCategoriesProvider =
    AutoDisposeNotifierProvider<
      HiddenOccurrenceCategories,
      Set<String>
    >.internal(
      HiddenOccurrenceCategories.new,
      name: r'hiddenOccurrenceCategoriesProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$hiddenOccurrenceCategoriesHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

typedef _$HiddenOccurrenceCategories = AutoDisposeNotifier<Set<String>>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package
