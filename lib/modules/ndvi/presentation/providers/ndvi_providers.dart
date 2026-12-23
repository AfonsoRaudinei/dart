import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_refined_entitlement_provider.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_remote_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/ndvi_cache_policy.dart';
import 'package:soloforte_app/modules/ndvi/data/repositories/i_ndvi_repository.dart';
import 'package:soloforte_app/modules/ndvi/data/repositories/ndvi_repository_impl.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/ndvi/presentation/providers/ndvi_date_nav_provider.dart';

final ndviLocalDatasourceProvider = Provider<NdviLocalDatasource>(
  (_) => NdviLocalDatasource(),
);

final ndviRemoteDatasourceProvider = Provider<NdviRemoteDatasource>(
  (_) => NdviRemoteDatasource(Supabase.instance.client),
);

final ndviCachePolicyProvider = Provider<NdviCachePolicy>(
  (ref) => PreferencesNdviCachePolicy(ref.watch(preferencesServiceProvider)),
);

/// Talhões exibindo imagens salvas porque a última atualização falhou.
final ndviStaleFieldsProvider = StateProvider<Set<String>>(
  (_) => const <String>{},
);

/// Talhões com "Recarregar" em andamento. As imagens salvas seguem na tela.
final ndviRefreshingFieldsProvider = StateProvider<Set<String>>(
  (_) => const <String>{},
);

final ndviRepositoryProvider = Provider<INdviRepository>((ref) {
  final local = ref.watch(ndviLocalDatasourceProvider);
  final remote = ref.watch(ndviRemoteDatasourceProvider);
  final fieldLookup = ref.watch(iFieldLookupProvider);
  final cachePolicy = ref.watch(ndviCachePolicyProvider);
  final entitlement = ref.watch(ndviRefinedEntitlementProvider);
  final staleFields = ref.read(ndviStaleFieldsProvider.notifier);
  return NdviRepositoryImpl(
    local,
    remote,
    fieldLookup,
    cachePolicy: cachePolicy,
    isRefinedEnabled: () => entitlement.isNdviRefinedEnabled,
    spectralIndex: () => ref.read(mapNdviSpectralIndexProvider),
    onStaleChanged: (fieldId, stale) {
      if (staleFields.state.contains(fieldId) == stale) return;
      staleFields.state = stale
          ? {...staleFields.state, fieldId}
          : ({...staleFields.state}..remove(fieldId));
    },
  );
});

final ndviImagesProvider = FutureProvider.family
    .autoDispose<List<NdviImage>, String>(
      (ref, fieldId) => ref.watch(ndviRepositoryProvider).getByFieldId(
        fieldId,
        spectralIndex: ref.watch(mapNdviSpectralIndexProvider),
      ),
    );

/// Datas do talhão com overlay NDVI no mapa. Sem overlay, não consulta o repositório.
final mapNdviDateChoicesProvider = Provider<AsyncValue<List<NdviImage>>>((ref) {
  final fieldId = ref.watch(mapNdviOverlayFieldIdProvider);
  ref.watch(mapNdviSpectralIndexProvider);
  if (fieldId == null || fieldId.isEmpty) {
    return const AsyncData(<NdviImage>[]);
  }
  return ref.watch(ndviImagesProvider(fieldId));
});

final ndviLatestProvider = FutureProvider.family
    .autoDispose<NdviImage?, String>(
      (ref, fieldId) =>
          ref.watch(ndviRepositoryProvider).getLatestByFieldId(
            fieldId,
            spectralIndex: ref.watch(mapNdviSpectralIndexProvider),
          ),
    );

/// Busca lazy da imagem da data selecionada quando só existe stub no cache.
/// O resultado diz à tela se a data está baixando, falhou ou não tem cena.
final ndviEnsureCurrentDateProvider = FutureProvider.family
    .autoDispose<NdviImage?, String>((ref, fieldId) async {
      final images = await ref.watch(ndviImagesProvider(fieldId).future);
      if (images.isEmpty) return null;

      final index = ref.watch(ndviDateIndexProvider(fieldId));
      final safeIndex = index.clamp(0, images.length - 1);
      final current = images[safeIndex];
      if (ndviImageHasRenderableData(current)) return current;
      if (normalizeNdviSource(current.source) == 'unavailable') return current;

      final dateKey = ndviImageDateKey(current.imageDate);
      final ensured = await ref
          .read(ndviRepositoryProvider)
          .ensureImageForDate(
            fieldId,
            dateKey,
            spectralIndex: ref.read(mapNdviSpectralIndexProvider),
          );
      // Só recarrega o índice se o cache mudou nesta data. Falha passageira não
      // é gravada: recarregar aqui pediria a mesma data sem parar.
      if (ensured != null &&
          ndviImageDateKey(ensured.imageDate) == dateKey &&
          (ndviImageHasRenderableData(ensured) ||
              ndviIsDefinitiveFailure(ensured.sentinelDegradedReason))) {
        ref.invalidate(ndviImagesProvider(fieldId));
      }
      return ensured;
    });
