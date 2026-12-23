import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_drawing_visible_field_resolver.dart';
import 'package:soloforte_app/core/contracts/i_drawing_visible_field_resolver_provider.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_field_cache_retarget.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_field_cache_retarget_provider.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_latest_lookup.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_latest_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/ndvi_latest_summary.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';

void main() {
  test('sem data selecionada pede a última imagem', () async {
    final lookup = _RecordingLookup();
    final container = _container(lookup);
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    final summary = await container.read(mapNdviOverlaySummaryProvider.future);

    expect(lookup.requestedDates, [null]);
    expect(summary?.imageDate, DateTime(2026, 10, 28));
    expect(container.read(mapNdviOverlayDateErrorProvider), isNull);
  });

  test('data selecionada pede essa imagem', () async {
    final lookup = _RecordingLookup();
    final container = _container(lookup);
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    container.read(mapNdviSelectedDateProvider.notifier).state =
        const MapNdviDateSelection(fieldId: 'f1', dateKey: '2026-10-16');

    final summary = await container.read(mapNdviOverlaySummaryProvider.future);

    expect(lookup.requestedDates, ['2026-10-16']);
    expect(summary?.imageDate, DateTime(2026, 10, 16));
  });

  test('falha da data nova mantém o raster anterior e marca erro', () async {
    final lookup = _RecordingLookup();
    final container = _container(lookup);
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    final first = await container.read(mapNdviOverlaySummaryProvider.future);
    expect(first?.imageDate, DateTime(2026, 10, 28));

    lookup.failKey = '2026-10-10';
    container.read(mapNdviSelectedDateProvider.notifier).state =
        const MapNdviDateSelection(fieldId: 'f1', dateKey: '2026-10-10');
    final kept = await container.read(mapNdviOverlaySummaryProvider.future);

    expect(kept?.imageDate, DateTime(2026, 10, 28));
    expect(
      container.read(mapNdviOverlayDateErrorProvider),
      const MapNdviDateError(fieldId: 'f1', dateKey: '2026-10-10'),
    );
    expect(
      container.read(mapNdviSelectedDateProvider)?.dateKey,
      '2026-10-10',
    );
  });

  test('resposta em outra data alinha a seleção', () async {
    final lookup = _RecordingLookup()..alternateDateKey = '2026-10-20';
    final container = _container(lookup);
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    container.read(mapNdviSelectedDateProvider.notifier).state =
        const MapNdviDateSelection(fieldId: 'f1', dateKey: '2026-10-16');
    await container.read(mapNdviOverlaySummaryProvider.future);

    expect(
      container.read(mapNdviSelectedDateProvider)?.dateKey,
      '2026-10-20',
    );
  });

  test('falha sem raster anterior propaga o erro', () async {
    final lookup = _RecordingLookup()..failKey = '2026-10-10';
    final container = _container(lookup);
    addTearDown(container.dispose);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    container.read(mapNdviSelectedDateProvider.notifier).state =
        const MapNdviDateSelection(fieldId: 'f1', dateKey: '2026-10-10');

    await expectLater(
      container.read(mapNdviOverlaySummaryProvider.future),
      throwsA(isA<StateError>()),
    );
  });

  test('retarget alinha expansion da toolbar ao id visível', () async {
    final lookup = _RecordingLookup();
    final retargetResolver = _RetargetingVisibleFieldResolver(
      fromFieldId: 'raw-1',
      toFieldId: 'visible-1',
    );
    final container = ProviderContainer(
      overrides: [
        ndviLatestLookupProvider.overrideWithValue(lookup),
        drawingVisibleFieldResolverProvider.overrideWithValue(
          retargetResolver,
        ),
        ndviFieldCacheRetargetProvider.overrideWithValue(
          const _NoOpNdviCacheRetarget(),
        ),
      ],
    );
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'raw-1';
    container
        .read(mapNdviToolbarExpandedFieldIdProvider.notifier)
        .state = 'raw-1';
    await container.read(mapNdviOverlaySummaryProvider.future);

    expect(retargetResolver.resolveCalls, contains('visible-1'));
    expect(lookup.requestedFieldIds, contains('visible-1'));
    expect(container.read(mapNdviOverlayFieldIdProvider), 'visible-1');
    expect(container.read(mapNdviToolbarExpandedFieldIdProvider), 'visible-1');
  });

  test('trocar o talhão do overlay descarta a data escolhida', () async {
    final lookup = _RecordingLookup();
    final container = _container(lookup);
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    container.read(mapNdviSelectedDateProvider.notifier).state =
        const MapNdviDateSelection(fieldId: 'f1', dateKey: '2026-10-16');
    await container.read(mapNdviOverlaySummaryProvider.future);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = null;
    await container.read(mapNdviOverlaySummaryProvider.future);

    expect(container.read(mapNdviSelectedDateProvider), isNull);
    expect(container.read(mapNdviRetainedSummaryProvider), isNull);
  });

  test('troca de índice espectral pede lookup com NDRE', () async {
    final lookup = _RecordingLookup();
    final container = _container(lookup);
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    await container.read(mapNdviOverlaySummaryProvider.future);
    expect(lookup.requestedSpectralIndices, [NdviSpectralIndex.ndvi]);

    container.read(mapNdviSpectralIndexProvider.notifier).state =
        NdviSpectralIndex.ndre;
    await container.read(mapNdviOverlaySummaryProvider.future);
    expect(lookup.requestedSpectralIndices, [
      NdviSpectralIndex.ndvi,
      NdviSpectralIndex.ndre,
    ]);
  });

  test('resposta atrasada de índice antigo não prevalece', () async {
    final lookup = _RaceLookup();
    final container = _container(lookup);
    addTearDown(container.dispose);
    final keep = container.listen(mapNdviOverlaySummaryProvider, (_, __) {});
    addTearDown(keep.close);

    container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
    container.read(mapNdviSpectralIndexProvider.notifier).state =
        NdviSpectralIndex.ndvi;
    final blockedNdvi = container.read(mapNdviOverlaySummaryProvider.future);

    container.read(mapNdviSpectralIndexProvider.notifier).state =
        NdviSpectralIndex.ndre;
    final ndreSummary =
        await container.read(mapNdviOverlaySummaryProvider.future);
    expect(ndreSummary?.sourceLabel, 'Sentinel NDRE');

    lookup.releaseBlockedNdvi?.complete();
    final staleNdvi = await blockedNdvi;
    expect(staleNdvi?.sourceLabel, isNot('Sentinel NDVI'));

    expect(
      container.read(mapNdviOverlaySummaryProvider).valueOrNull?.sourceLabel,
      'Sentinel NDRE',
    );
  });
}

ProviderContainer _container(INdviLatestLookup lookup) {
  return ProviderContainer(
    overrides: [
      ndviLatestLookupProvider.overrideWithValue(lookup),
      drawingVisibleFieldResolverProvider.overrideWithValue(
        const _PassthroughVisibleFieldResolver(),
      ),
      ndviFieldCacheRetargetProvider.overrideWithValue(
        const _NoOpNdviCacheRetarget(),
      ),
    ],
  );
}

class _PassthroughVisibleFieldResolver implements IDrawingVisibleFieldResolver {
  const _PassthroughVisibleFieldResolver();

  @override
  Future<String?> resolveVisibleFieldId(String fieldId) async => fieldId;
}

class _RetargetingVisibleFieldResolver implements IDrawingVisibleFieldResolver {
  _RetargetingVisibleFieldResolver({
    required this.fromFieldId,
    required this.toFieldId,
  });

  final String fromFieldId;
  final String toFieldId;
  final List<String> resolveCalls = [];

  @override
  Future<String?> resolveVisibleFieldId(String fieldId) async {
    resolveCalls.add(fieldId);
    if (fieldId == fromFieldId) return toFieldId;
    return fieldId;
  }
}

class _NoOpNdviCacheRetarget implements INdviFieldCacheRetarget {
  const _NoOpNdviCacheRetarget();

  @override
  Future<void> retargetFieldCache(String fromFieldId, String toFieldId) async {}
}

class _RaceLookup implements INdviLatestLookup {
  Completer<void>? releaseBlockedNdvi;
  var _blockedNdviOnce = false;

  @override
  Future<NdviLatestSummary?> getLatest(
    String fieldId, {
    String? imageDate,
    DateTime? onOrBefore,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    if (spectralIndex == NdviSpectralIndex.ndvi && !_blockedNdviOnce) {
      _blockedNdviOnce = true;
      releaseBlockedNdvi = Completer<void>();
      await releaseBlockedNdvi!.future;
    }
    return NdviLatestSummary(
      imageDate: DateTime.parse(imageDate ?? '2026-10-28'),
      ndviMean: spectralIndex == NdviSpectralIndex.ndre ? 0.7 : 0.5,
      ndviMin: 0.1,
      ndviMax: 0.9,
      sourceLabel: spectralIndex == NdviSpectralIndex.ndre
          ? 'Sentinel NDRE'
          : 'Sentinel NDVI',
      source: 'sentinel',
      isColormap: true,
      imageUrl: 'https://example.com/${spectralIndex.wire}.png',
    );
  }
}

class _RecordingLookup implements INdviLatestLookup {
  final List<String?> requestedDates = [];
  final List<String> requestedFieldIds = [];
  final List<NdviSpectralIndex> requestedSpectralIndices = [];
  String? failKey;
  String? alternateDateKey;

  @override
  Future<NdviLatestSummary?> getLatest(
    String fieldId, {
    String? imageDate,
    DateTime? onOrBefore,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    requestedFieldIds.add(fieldId);
    requestedDates.add(imageDate);
    requestedSpectralIndices.add(spectralIndex);
    if (imageDate != null && imageDate == failKey) {
      throw StateError('ndvi-offline');
    }
    final resolvedDate = alternateDateKey ?? imageDate ?? '2026-10-28';
    return NdviLatestSummary(
      imageDate: DateTime.parse(resolvedDate),
      ndviMean: 0.5,
      ndviMin: 0.1,
      ndviMax: 0.9,
      sourceLabel: 'Sentinel NDVI',
      source: 'sentinel',
      isColormap: true,
      imageUrl: 'https://example.com/ndvi.png',
    );
  }
}
