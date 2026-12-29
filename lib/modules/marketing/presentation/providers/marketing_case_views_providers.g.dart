// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'marketing_case_views_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$marketingCaseViewsRepositoryHash() =>
    r'83d3eba80162ac0d4e908159b9c3285d37232590';

/// See also [marketingCaseViewsRepository].
@ProviderFor(marketingCaseViewsRepository)
final marketingCaseViewsRepositoryProvider =
    Provider<MarketingCaseViewsRepository>.internal(
      marketingCaseViewsRepository,
      name: r'marketingCaseViewsRepositoryProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$marketingCaseViewsRepositoryHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef MarketingCaseViewsRepositoryRef =
    ProviderRef<MarketingCaseViewsRepository>;
String _$marketingCaseViewHash() => r'63f7c440b504d19086ddd46d4d22fc65bab87028';

/// Copied from Dart SDK
class _SystemHash {
  _SystemHash._();

  static int combine(int hash, int value) {
    // ignore: parameter_assignments
    hash = 0x1fffffff & (hash + value);
    // ignore: parameter_assignments
    hash = 0x1fffffff & (hash + ((0x0007ffff & hash) << 10));
    return hash ^ (hash >> 6);
  }

  static int finish(int hash) {
    // ignore: parameter_assignments
    hash = 0x1fffffff & (hash + ((0x03ffffff & hash) << 3));
    // ignore: parameter_assignments
    hash = hash ^ (hash >> 11);
    return 0x1fffffff & (hash + ((0x00003fff & hash) << 15));
  }
}

/// Registra a abertura da ficha e, só para o autor, devolve quem viu.
///
/// autoDispose: cada abertura da ficha registra de novo. Falha vira `null`
/// (seção escondida); a ficha nunca depende desta chamada.
///
/// Copied from [marketingCaseView].
@ProviderFor(marketingCaseView)
const marketingCaseViewProvider = MarketingCaseViewFamily();

/// Registra a abertura da ficha e, só para o autor, devolve quem viu.
///
/// autoDispose: cada abertura da ficha registra de novo. Falha vira `null`
/// (seção escondida); a ficha nunca depende desta chamada.
///
/// Copied from [marketingCaseView].
class MarketingCaseViewFamily
    extends Family<AsyncValue<MarketingCaseAudience?>> {
  /// Registra a abertura da ficha e, só para o autor, devolve quem viu.
  ///
  /// autoDispose: cada abertura da ficha registra de novo. Falha vira `null`
  /// (seção escondida); a ficha nunca depende desta chamada.
  ///
  /// Copied from [marketingCaseView].
  const MarketingCaseViewFamily();

  /// Registra a abertura da ficha e, só para o autor, devolve quem viu.
  ///
  /// autoDispose: cada abertura da ficha registra de novo. Falha vira `null`
  /// (seção escondida); a ficha nunca depende desta chamada.
  ///
  /// Copied from [marketingCaseView].
  MarketingCaseViewProvider call({
    required String caseId,
    required bool isAuthor,
  }) {
    return MarketingCaseViewProvider(caseId: caseId, isAuthor: isAuthor);
  }

  @override
  MarketingCaseViewProvider getProviderOverride(
    covariant MarketingCaseViewProvider provider,
  ) {
    return call(caseId: provider.caseId, isAuthor: provider.isAuthor);
  }

  static const Iterable<ProviderOrFamily>? _dependencies = null;

  @override
  Iterable<ProviderOrFamily>? get dependencies => _dependencies;

  static const Iterable<ProviderOrFamily>? _allTransitiveDependencies = null;

  @override
  Iterable<ProviderOrFamily>? get allTransitiveDependencies =>
      _allTransitiveDependencies;

  @override
  String? get name => r'marketingCaseViewProvider';
}

/// Registra a abertura da ficha e, só para o autor, devolve quem viu.
///
/// autoDispose: cada abertura da ficha registra de novo. Falha vira `null`
/// (seção escondida); a ficha nunca depende desta chamada.
///
/// Copied from [marketingCaseView].
class MarketingCaseViewProvider
    extends AutoDisposeFutureProvider<MarketingCaseAudience?> {
  /// Registra a abertura da ficha e, só para o autor, devolve quem viu.
  ///
  /// autoDispose: cada abertura da ficha registra de novo. Falha vira `null`
  /// (seção escondida); a ficha nunca depende desta chamada.
  ///
  /// Copied from [marketingCaseView].
  MarketingCaseViewProvider({required String caseId, required bool isAuthor})
    : this._internal(
        (ref) => marketingCaseView(
          ref as MarketingCaseViewRef,
          caseId: caseId,
          isAuthor: isAuthor,
        ),
        from: marketingCaseViewProvider,
        name: r'marketingCaseViewProvider',
        debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
            ? null
            : _$marketingCaseViewHash,
        dependencies: MarketingCaseViewFamily._dependencies,
        allTransitiveDependencies:
            MarketingCaseViewFamily._allTransitiveDependencies,
        caseId: caseId,
        isAuthor: isAuthor,
      );

  MarketingCaseViewProvider._internal(
    super._createNotifier, {
    required super.name,
    required super.dependencies,
    required super.allTransitiveDependencies,
    required super.debugGetCreateSourceHash,
    required super.from,
    required this.caseId,
    required this.isAuthor,
  }) : super.internal();

  final String caseId;
  final bool isAuthor;

  @override
  Override overrideWith(
    FutureOr<MarketingCaseAudience?> Function(MarketingCaseViewRef provider)
    create,
  ) {
    return ProviderOverride(
      origin: this,
      override: MarketingCaseViewProvider._internal(
        (ref) => create(ref as MarketingCaseViewRef),
        from: from,
        name: null,
        dependencies: null,
        allTransitiveDependencies: null,
        debugGetCreateSourceHash: null,
        caseId: caseId,
        isAuthor: isAuthor,
      ),
    );
  }

  @override
  AutoDisposeFutureProviderElement<MarketingCaseAudience?> createElement() {
    return _MarketingCaseViewProviderElement(this);
  }

  @override
  bool operator ==(Object other) {
    return other is MarketingCaseViewProvider &&
        other.caseId == caseId &&
        other.isAuthor == isAuthor;
  }

  @override
  int get hashCode {
    var hash = _SystemHash.combine(0, runtimeType.hashCode);
    hash = _SystemHash.combine(hash, caseId.hashCode);
    hash = _SystemHash.combine(hash, isAuthor.hashCode);

    return _SystemHash.finish(hash);
  }
}

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
mixin MarketingCaseViewRef
    on AutoDisposeFutureProviderRef<MarketingCaseAudience?> {
  /// The parameter `caseId` of this provider.
  String get caseId;

  /// The parameter `isAuthor` of this provider.
  bool get isAuthor;
}

class _MarketingCaseViewProviderElement
    extends AutoDisposeFutureProviderElement<MarketingCaseAudience?>
    with MarketingCaseViewRef {
  _MarketingCaseViewProviderElement(super.provider);

  @override
  String get caseId => (origin as MarketingCaseViewProvider).caseId;
  @override
  bool get isAuthor => (origin as MarketingCaseViewProvider).isAuthor;
}

// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package
