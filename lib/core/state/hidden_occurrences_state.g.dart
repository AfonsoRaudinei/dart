// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'hidden_occurrences_state.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$hiddenOccurrencesHash() => r'c45842cac76cf3a50b34564ccbd7243116d3adbd';

/// Ocorrências que a pessoa tirou do próprio mapa.
///
/// Preferência por usuário, só neste aparelho: não altera a ocorrência,
/// não sincroniza e não afeta lista, exportação ou relatórios.
///
/// Copied from [HiddenOccurrences].
@ProviderFor(HiddenOccurrences)
final hiddenOccurrencesProvider =
    AutoDisposeNotifierProvider<HiddenOccurrences, Set<String>>.internal(
      HiddenOccurrences.new,
      name: r'hiddenOccurrencesProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$hiddenOccurrencesHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

typedef _$HiddenOccurrences = AutoDisposeNotifier<Set<String>>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package
