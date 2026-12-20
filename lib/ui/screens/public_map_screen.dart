import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/components/brand/soloforte_lockup.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../components/public_map/access_button.dart';
import '../components/public_map/public_access_cta_policy.dart';
import '../components/public_map/public_map_entry_constants.dart';
import '../components/public_map/public_map_tagline_carousel.dart';
import '../components/public_map/public_publication_pins.dart';
import '../components/public_map/public_publication_preview.dart';
import '../components/public_map/error_overlay.dart';
import '../components/public_map/loading_overlay.dart';
import '../../modules/public/providers/public_location_provider.dart';
import '../../modules/public/providers/public_publications_provider.dart';
import '../../modules/marketing/presentation/providers/marketing_providers.dart';
import '../../modules/marketing/domain/marketing_case_visibility.dart';
import '../../modules/marketing/domain/marketing_map_pin_dedup.dart';
import '../../modules/marketing/presentation/widgets/marketing_case_marker.dart';
import '../../modules/marketing/presentation/widgets/marketing_case_sheet.dart';
import '../../core/config/map_config.dart';
import '../../core/constants/layout_constants.dart';
import '../../core/permissions/permission_provider.dart';
import '../../core/permissions/location_permission_gate.dart';
import '../../core/session/session_controller.dart';
import '../../core/state/story_chrome_state.dart';
import '../../core/widgets/map/floating_map_pin.dart';

/// GPS de entrada não recentraliza quando a volta da story já tem um ponto.
bool shouldRecenterPublicMapOnGpsEntry({required bool hasStoryReturn}) =>
    !hasStoryReturn;

class PublicMapScreen extends ConsumerStatefulWidget {
  const PublicMapScreen({super.key});

  @override
  ConsumerState<PublicMapScreen> createState() => _PublicMapScreenState();
}

class _PublicMapScreenState extends ConsumerState<PublicMapScreen> {
  final MapController _mapController = MapController();
  double _currentZoom = PublicMapEntryConstants.kPublicMapEntryZoom;
  bool _mapReady = false;
  LatLng? _storyFocus;

  /// Case cujo sheet estava aberto antes da story. Lido só na criação:
  /// o mapa que sai para a story não reabre nada.
  String? _sheetDaStory;

  @override
  void initState() {
    super.initState();
    _sheetDaStory = ref.read(storyReturnCaseIdProvider);
    final storyPoint = ref.read(storyReturnPointProvider);
    if (storyPoint != null) {
      _storyFocus = storyPoint;
      _currentZoom = PublicMapEntryConstants.kPublicMapLocationTapZoom;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (storyPoint != null) {
        ref.read(storyReturnPointProvider.notifier).state = null;
      }
      _requestLocationPermission(
        centerOnUser: shouldRecenterPublicMapOnGpsEntry(
          hasStoryReturn: storyPoint != null,
        ),
      );
      _applyStoryFocusIfReady();
    });
  }

  Future<void> _requestLocationPermission({bool centerOnUser = true}) async {
    final permission = await ref.read(locationPermissionProvider.future);
    if (!mounted) return;
    if (permission == LocationPermission.denied) {
      final newPermission = await LocationPermissionGate.request();
      if (!mounted) return;
      _handlePermissionResult(newPermission, centerOnUser: centerOnUser);
    } else {
      _handlePermissionResult(permission, centerOnUser: centerOnUser);
    }
  }

  Future<void> _handlePermissionResult(
    LocationPermission permission, {
    required bool centerOnUser,
  }) async {
    if (permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always) {
      await ref.read(publicLocationNotifierProvider.notifier).requestLocation();
      if (!mounted || !centerOnUser) return;
      _centerOnUserAtEntryZoom();
    } else if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Permissão de localização negada permanentemente. Ative nas configurações do dispositivo.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  MapLayerTileConfig get _publicTileConfig => MapConfig.tileConfigForPublicMap(
    mapTilerApiKey: MapConfig.kMapTilerApiKey,
  );

  void _zoomIn() {
    final maxZoom = _publicTileConfig.maxZoom;
    final currentZoom = _mapController.camera.zoom;
    if (currentZoom < maxZoom) {
      final newZoom = (currentZoom + 1).clamp(3.0, maxZoom);
      _mapController.move(_mapController.camera.center, newZoom);
      setState(() => _currentZoom = newZoom);
    }
  }

  void _zoomOut() {
    final maxZoom = _publicTileConfig.maxZoom;
    final currentZoom = _mapController.camera.zoom;
    if (currentZoom > 3.0) {
      final newZoom = (currentZoom - 1).clamp(3.0, maxZoom);
      _mapController.move(_mapController.camera.center, newZoom);
      setState(() => _currentZoom = newZoom);
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _applyStoryFocusIfReady() {
    if (!_mapReady || _storyFocus == null) return;
    final point = _storyFocus!;
    _storyFocus = null;
    _mapController.move(
      point,
      PublicMapEntryConstants.kPublicMapLocationTapZoom,
    );
    if (!mounted) return;
    setState(
      () => _currentZoom = PublicMapEntryConstants.kPublicMapLocationTapZoom,
    );
  }

  /// Volta da story: reabre o sheet quando o case ouro estiver na lista.
  void _reabrirSheetDaStory() {
    final id = _sheetDaStory;
    if (id == null) return;
    final cases = ref.read(marketingCasesProvider).valueOrNull;
    if (cases == null) return;
    final matches = cases.where(
      (c) =>
          c.id == id &&
          MarketingCaseVisibility.isVisibleOnMapForAnonymous(marketingCase: c),
    );
    if (matches.isEmpty) return;
    final mCase = matches.first;
    _sheetDaStory = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(storyReturnCaseIdProvider.notifier).state = null;
      MarketingCaseSheet.show(context, mCase);
    });
  }

  Future<void> _centerOnUserAtEntryZoom() async {
    final position = await _resolveUserPosition();
    if (!mounted || position == null) return;
    _mapController.move(position, PublicMapEntryConstants.kPublicMapEntryZoom);
    setState(() => _currentZoom = PublicMapEntryConstants.kPublicMapEntryZoom);
  }

  Future<void> _moveToUserAtZoom(double zoom) async {
    final position = await _resolveUserPosition();
    if (!mounted || position == null) return;
    _mapController.move(position, zoom);
    setState(() => _currentZoom = zoom);
  }

  Future<void> _onLocationTap() async {
    final permission = await ref.read(locationPermissionProvider.future);
    if (!mounted) return;

    if (permission == LocationPermission.denied) {
      final newPermission = await LocationPermissionGate.request();
      if (!mounted) return;
      if (newPermission == LocationPermission.whileInUse ||
          newPermission == LocationPermission.always) {
        await _moveToUserAtZoom(
          PublicMapEntryConstants.kPublicMapLocationTapZoom,
        );
      }
      return;
    }

    if (permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always) {
      await _moveToUserAtZoom(
        PublicMapEntryConstants.kPublicMapLocationTapZoom,
      );
    }
  }

  Future<LatLng?> _resolveUserPosition() async {
    final locationState = ref.read(publicLocationNotifierProvider);

    if (locationState.status == PublicLocationStatus.available &&
        locationState.position != null) {
      return locationState.position;
    }

    await ref.read(publicLocationNotifierProvider.notifier).requestLocation();
    final updatedState = ref.read(publicLocationNotifierProvider);
    if (updatedState.status == PublicLocationStatus.available &&
        updatedState.position != null) {
      return updatedState.position;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    _reabrirSheetDaStory();
    final locationState = ref.watch(publicLocationNotifierProvider);
    final tileConfig = _publicTileConfig;
    final publicationsAsync = ref.watch(publicPublicationsProvider);
    final marketingCasesAsync = ref.watch(marketingCasesProvider);
    // CTA só para visitante confirmado — oculto no bootstrap (SessionUnknown)
    // e quando a sessão autenticada ainda não redirecionou para /map.
    final session = ref.watch(sessionControllerProvider);
    final showAccessCta = shouldShowPublicAccessCta(session);

    return Scaffold(
      // 🛡 IPA-123: background branco — visível antes dos tiles do FlutterMap
      // carregarem durante a janela isInitializing=true (debounce 300ms).
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Mapa como fundo
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _storyFocus ?? const LatLng(-23.5505, -46.6333),
              initialZoom: _currentZoom,
              minZoom: 3.0,
              maxZoom: tileConfig.maxZoom,
              // Norte sempre para cima — mesmo contrato do MapCanvas privado.
              // Sem isso o gesto de dois dedos girava a câmera e o norte
              // ficava nas laterais sem caminho de volta (pins já usam rotate:true).
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () {
                _mapReady = true;
                _mapController.rotate(0);
                _applyStoryFocusIfReady();
              },
              onPositionChanged: (camera, _) {
                if (camera.zoom == _currentZoom) return;
                setState(() => _currentZoom = camera.zoom);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: tileConfig.urlTemplate,
                userAgentPackageName: MapConfig.userAgent,
                subdomains: tileConfig.subdomains,
                maxZoom: tileConfig.maxZoom,
                maxNativeZoom: tileConfig.maxNativeZoom,
                retinaMode: tileConfig.retinaMode,
                additionalOptions: const {
                  'attribution': '', // Atribuição será no rodapé
                },
                fallbackUrl: tileConfig.fallbackUrl ?? MapConfig.fallbackStyle,
              ),

              // Pins de publicações públicas com animação fade in
              publicationsAsync.when(
                data: (publications) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 500),
                  child: MarkerLayer(
                    key: ValueKey('markers_${publications.length}'),
                    markers: PublicPublicationPins.createMarkers(
                      publications,
                      (publication) =>
                          showPublicPublicationPreview(context, publication),
                    ),
                  ),
                ),
                loading: () => const SizedBox.shrink(),
                error: (error, _) => const SizedBox.shrink(),
              ),

              // Pinos de Marketing (Apenas Ouro na tela deslogada)
              if (marketingCasesAsync.hasValue)
                ValueListenableBuilder<int>(
                  valueListenable: MarketingCaseMarker.aspectRevision,
                  builder: (_, __, ___) {
                    return MarkerLayer(
                      rotate: true,
                      markers:
                          deduplicateHighestMetalPerGroup(
                                marketingCasesAsync.value!
                                    .where(
                                      (mCase) =>
                                          MarketingCaseVisibility.isVisibleOnMapForAnonymous(
                                            marketingCase: mCase,
                                          ),
                                    )
                                    .toList(growable: false),
                              )
                              .where(
                                (mCase) => MarketingCaseMarker.isVisibleAtZoom(
                                  mCase.visibilidade,
                                  _currentZoom,
                                ),
                              )
                              .map((mCase) {
                                final bodyHeight =
                                    MarketingCaseMarker.pinHeight(
                                      mCase.visibilidade,
                                      zoom: _currentZoom,
                                      aspect: MarketingCaseMarker.cachedAspect(
                                        MarketingCaseMarker.primaryPhotoUrl(
                                          mCase,
                                        ),
                                      ),
                                    ) +
                                    MarketingCaseMarker.pointerHeight;
                                final height = FloatingMapPin.heightFor(
                                  bodyHeight,
                                );
                                return Marker(
                                  point: LatLng(mCase.lat, mCase.lng),
                                  width: MarketingCaseMarker.pinWidth(
                                    mCase.visibilidade,
                                    zoom: _currentZoom,
                                  ),
                                  height: height,
                                  alignment: FloatingMapPin.alignmentFor(
                                    height,
                                  ),
                                  child: FloatingMapPin(
                                    bodyHeight: bodyHeight,
                                    seed: LatLng(mCase.lat, mCase.lng),
                                    child: MarketingCaseMarker(
                                      marketingCase: mCase,
                                      zoom: _currentZoom,
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        MarketingCaseSheet.show(context, mCase);
                                      },
                                    ),
                                  ),
                                );
                              })
                              .toList(),
                    );
                  },
                ),

              // Ponto azul da localização do usuário - iOS style
              if (locationState.status == PublicLocationStatus.available &&
                  locationState.position != null)
                CircleLayer(
                  circles: [
                    // Círculo externo (halo suave)
                    CircleMarker(
                      point: locationState.position!,
                      radius: 35,
                      useRadiusInMeter: true,
                      color: const Color(0xFF007AFF).withValues(alpha: 0.12),
                      borderColor: const Color(
                        0xFF007AFF,
                      ).withValues(alpha: 0.2),
                      borderStrokeWidth: 1,
                    ),
                    // Círculo interno (ponto azul sólido)
                    CircleMarker(
                      point: locationState.position!,
                      radius: 10,
                      useRadiusInMeter: false,
                      color: const Color(0xFF007AFF),
                      borderColor: Colors.white,
                      borderStrokeWidth: 3,
                    ),
                  ],
                ),
            ],
          ),

          // Pill vertical: zoom + localização
          // Tamanho/insets alinhados ao padrão kMapActionColumnButtonSize
          // (REGRA-MAP-CHROME-1) usado na coluna direita do mapa autenticado.
          Positioned(
            top: MediaQuery.of(context).padding.top + kMapTopControlsTopInset,
            right: kMapTopControlsRightInset,
            child: RepaintBoundary(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  kMapActionColumnButtonSize / 2,
                ),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    width: kMapActionColumnButtonSize,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(
                        kMapActionColumnButtonSize / 2,
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.6),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.10),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PillButton(icon: Icons.add, onTap: _zoomIn),
                        const _PillDivider(),
                        _PillButton(icon: Icons.remove, onTap: _zoomOut),
                        const _PillDivider(),
                        _PillButton(
                          icon: Icons.my_location_rounded,
                          onTap: _onLocationTap,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Overlay de erro para publicações
          if (publicationsAsync.hasError)
            PublicMapErrorOverlay(
              message: 'Não foi possível carregar as publicações',
              icon: Icons.cloud_off_outlined,
              onRetry: () => ref.invalidate(publicPublicationsProvider),
            ),

          // Localização: permissão, GPS off ou erro — não só ícone do botão
          if (locationState.status == PublicLocationStatus.error ||
              locationState.status == PublicLocationStatus.permissionDenied ||
              locationState.status == PublicLocationStatus.serviceDisabled)
            PublicMapErrorOverlay(
              message:
                  locationState.errorMessage ??
                  'Não achamos sua posição. Confira o GPS e toque em Tentar de novo.',
              icon: Icons.location_off_outlined,
              onRetry: () => ref
                  .read(publicLocationNotifierProvider.notifier)
                  .requestLocation(),
            ),

          // Loading overlay para publicações
          if (publicationsAsync.isLoading) const PublicationsLoadingOverlay(),

          // Faixa inferior: tagline fade + CTA compacto (SessionPublic).
          // Degradê e carrossel são IgnorePointer — só o InkWell do CTA
          // captura toque; o mapa continua pan/zoom no restante.
          if (showAccessCta)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  IgnorePointer(
                    child: Container(
                      height:
                          PublicMapEntryConstants.kPublicMapBottomScrimHeight,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.35),
                            Colors.black.withValues(alpha: 0.65),
                            Colors.black.withValues(alpha: 0.82),
                          ],
                          stops: const [0.0, 0.4, 0.75, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).padding.bottom + 8,
                    ),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PublicMapTaglineCarousel(),
                        SizedBox(height: 10),
                        // Logo e CTA na mesma linha: sobra mais mapa.
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 24),
                          child: Row(
                            children: [
                              SoloForteLockup(
                                markHeight: 30,
                                markBackdrop: true,
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: AccessSoloForteButton(compact: true),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Botão individual dentro do pill
class _PillButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _PillButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: kMapActionColumnButtonSize,
        height: kMapActionColumnButtonSize,
        child: Icon(
          icon,
          size: 22,
          color: Colors.black.withValues(alpha: 0.70),
        ),
      ),
    );
  }
}

/// Divisor entre botões do pill
class _PillDivider extends StatelessWidget {
  const _PillDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: Colors.black.withValues(alpha: 0.12),
    );
  }
}
