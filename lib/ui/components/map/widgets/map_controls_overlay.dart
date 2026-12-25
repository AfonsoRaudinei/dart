import 'dart:async';

// Removed dart:ui
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import '../../../../../../core/design/sf_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../modules/dashboard/providers/location_providers.dart';
import '../../../../modules/dashboard/domain/location_state.dart';
import '../../../../modules/map/presentation/providers/map_location_mode_provider.dart';
import '../../../../modules/settings/presentation/providers/settings_providers.dart';
import '../../../../core/constants/layout_constants.dart';
import '../../../screens/map/providers/map_bottom_left_chrome_height_provider.dart';
import '../../../../core/config/brazil_satellite_mosaic_overlay.dart';
import '../../../../core/config/cerrado_satellite_overlay.dart';
import '../../../../core/domain/map_basemap_labels.dart';
import '../../../../core/domain/map_models.dart';
import '../../../../core/services/inpe_stac_acquisition_label_service.dart';
import '../../../../core/state/hidden_occurrence_categories_state.dart';
import '../../../../core/state/map_state.dart';
import '../../../../core/utils/area_display_format.dart';
import '../../../../modules/drawing/domain/drawing_state.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_bottom_toolbar_overlay.dart';
import '../../../../modules/drawing/presentation/widgets/vertex_handle_drag_preview.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../modules/map/presentation/widgets/visit_active_card.dart';
import 'map_button_3d.dart';
import 'selected_talhao_card.dart';

part 'map_controls_location_button.dart';
part 'map_controls_measurement.dart';

Color _themeColor(String theme) {
  switch (theme) {
    case 'green':
      return const Color(0xFF4CAF50);
    case 'black':
      return const Color(0xFF212121);
    case 'blue':
    default:
      return const Color(0xFF1976D2);
  }
}

/// Overlay de controles do mapa (header, botões, check-in).
/// Observa apenas locationStateProvider para status do GPS.
class MapControlsOverlay extends ConsumerStatefulWidget {
  final VoidCallback onCenterUser;
  final ValueChanged<MapLocationMode> onLocationModeChanged;
  final VoidCallback onOpenMapTools;
  final VoidCallback? onLongPressMapTools;
  final bool isCampoTestArmed;
  final Function(int, String) onTabSelected;
  final bool isDrawMode;
  final bool isCheckInActive;
  final bool showCheckInAction;
  final Widget? topLeftCard;
  final LatLng currentCenter;
  final double currentZoom;
  final DrawingState drawingState;
  final bool holeCutActive;
  final VoidCallback onFinishDrawing;
  final VoidCallback onCancelDrawing;
  final VoidCallback onSaveEdit;
  final VoidCallback onCancelEdit;
  final VoidCallback onUndoEdit;
  final VoidCallback? onUndoDrawing; // Undo no modo drawing
  final bool canUndo;
  final VoidCallback? onStartHoleCutFromEdit;
  final VoidCallback? onStartHoleCutFromDrawing;
  final DrawingTool drawingTool;
  final bool canStartHoleCutFromSketch;
  final VoidCallback? onRemoveHoleRing;
  final bool editHasHoleRings;
  final bool canRemoveHoleRing;
  final VoidCallback? onRemoveVertex;
  final bool canRemoveVertex;
  final VoidCallback? onDeleteEditingFeature;

  final double measurementAreaHa;
  final double measurementPerimeterKm;
  final VertexHandleDragPreview? vertexDragPreview;
  final double? measurementAzimuthDeg;
  final double gpsAccuracyM;
  final String? editingFieldName;

  const MapControlsOverlay({
    super.key,
    required this.onCenterUser,
    required this.onLocationModeChanged,
    required this.onOpenMapTools,
    this.onLongPressMapTools,
    this.isCampoTestArmed = false,
    required this.isDrawMode,
    this.isCheckInActive = false,
    this.showCheckInAction = true,
    this.topLeftCard,
    required this.currentCenter,
    required this.currentZoom,
    required this.onTabSelected,
    required this.drawingState,
    this.holeCutActive = false,
    required this.onFinishDrawing,
    required this.onCancelDrawing,
    required this.onSaveEdit,
    required this.onCancelEdit,
    required this.onUndoEdit,
    this.onUndoDrawing,
    this.canUndo = false,
    this.onStartHoleCutFromEdit,
    this.onStartHoleCutFromDrawing,
    this.drawingTool = DrawingTool.none,
    this.canStartHoleCutFromSketch = false,
    this.onRemoveHoleRing,
    this.editHasHoleRings = false,
    this.canRemoveHoleRing = false,
    this.onRemoveVertex,
    this.canRemoveVertex = false,
    this.onDeleteEditingFeature,
    this.measurementAreaHa = 0,
    this.measurementPerimeterKm = 0,
    this.vertexDragPreview,
    this.measurementAzimuthDeg,
    this.gpsAccuracyM = 0,
    this.editingFieldName,
  });

  @override
  ConsumerState<MapControlsOverlay> createState() => _MapControlsOverlayState();
}

class _MapControlsOverlayState extends ConsumerState<MapControlsOverlay> {
  bool _showMeasurementDetails = false;

  bool get _holeCutArmed =>
      widget.holeCutActive && widget.drawingState == DrawingState.armed;

  bool get _showsBottomDrawingToolbar =>
      widget.drawingState == DrawingState.drawing ||
      widget.drawingState == DrawingState.editing ||
      _holeCutArmed;

  bool get _hidesCheckInForDrawing =>
      widget.isDrawMode ||
      widget.drawingState == DrawingState.drawing ||
      widget.drawingState == DrawingState.editing ||
      _holeCutArmed;

  VoidCallback? _holeCutCallback() {
    if (widget.holeCutActive) return null;
    if (widget.drawingState == DrawingState.editing) {
      return widget.onStartHoleCutFromEdit;
    }
    if (widget.drawingState == DrawingState.drawing &&
        widget.drawingTool == DrawingTool.polygon) {
      return widget.onStartHoleCutFromDrawing;
    }
    return null;
  }

  VoidCallback? _removeVertexCallback() {
    if (widget.drawingState == DrawingState.editing ||
        (widget.drawingState == DrawingState.drawing &&
            widget.drawingTool == DrawingTool.polygon)) {
      return widget.onRemoveVertex;
    }
    return null;
  }

  VoidCallback? _deleteEditingFeatureCallback() {
    if (widget.drawingState != DrawingState.editing) return null;
    return widget.onDeleteEditingFeature;
  }

  bool _holeCutEnabled() {
    if (widget.holeCutActive) return false;
    if (widget.drawingState == DrawingState.editing) return true;
    if (widget.drawingState == DrawingState.drawing &&
        widget.drawingTool == DrawingTool.polygon) {
      return widget.canStartHoleCutFromSketch;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // Use SafeArea top padding to ensure elements are below the status bar/notch
    final safeTop = MediaQuery.of(context).padding.top;
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final activeColor = _themeColor(ref.watch(themeProvider));
    final areaUnit = ref.watch(areaDisplayUnitProvider);
    final distanceUnit = ref.watch(distanceDisplayUnitProvider);
    final showEditingPill =
        widget.drawingState == DrawingState.editing &&
        widget.editingFieldName != null &&
        widget.editingFieldName!.trim().isNotEmpty;
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: MapBottomLeftChromeHeightReporter(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                    left: kMapContextCardLeftInset,
                    right:
                        kMapActionColumnRightInset +
                        kMapActionColumnButtonSize +
                        kMapContextCardColumnGap,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      widget.topLeftCard ?? const VisitActiveCard(),
                      // Produtor já tem contexto no ProducerMapContextCard.
                      if (widget.topLeftCard == null)
                        const SelectedTalhaoCard(),
                    ],
                  ),
                ),
                if (_showsBottomDrawingToolbar) ...[
                  const SizedBox(height: kMapContextCardToolbarGap),
                  // Redo não entra na toolbar (paridade com desenho / modelo Imagem 4).
                  // DrawingController.redoEdit() permanece no domínio para uso futuro.
                  DrawingBottomToolbarOverlay(
                    onConfirm: widget.drawingState == DrawingState.editing
                        ? widget.onSaveEdit
                        : widget.onFinishDrawing,
                    onUndo: widget.drawingState == DrawingState.editing
                        ? widget.onUndoEdit
                        : (widget.onUndoDrawing ?? () {}),
                    onCancel: widget.drawingState == DrawingState.editing
                        ? widget.onCancelEdit
                        : widget.onCancelDrawing,
                    canUndo: widget.canUndo,
                    // Confirmar fica habilitado no sketch. Cruzamento do anel
                    // fechado é recusado em completeDrawing, não aqui.
                    canConfirm: true,
                    measurementAreaHa: widget.measurementAreaHa,
                    measurementPerimeterKm: widget.measurementPerimeterKm,
                    vertexDragPreview: widget.vertexDragPreview,
                    measurementAzimuthDeg: widget.measurementAzimuthDeg,
                    gpsAccuracyM: widget.gpsAccuracyM,
                    areaUnit: areaUnit,
                    onAreaUnit: (u) =>
                        ref.read(areaDisplayUnitProvider.notifier).setUnit(u),
                    showMeasurementDetails: _showMeasurementDetails,
                    onToggleMeasurementDetails: () {
                      setState(() {
                        _showMeasurementDetails = !_showMeasurementDetails;
                      });
                    },
                    distanceUnit: distanceUnit,
                    onDistanceUnit: (u) => ref
                        .read(distanceDisplayUnitProvider.notifier)
                        .setUnit(u),
                    onStartHoleCut: _holeCutCallback(),
                    canStartHoleCut: _holeCutEnabled(),
                    onRemoveHoleRing: widget.onRemoveHoleRing,
                    showRemoveHoleRing:
                        widget.drawingState == DrawingState.editing &&
                        widget.editHasHoleRings,
                    canRemoveHoleRing: widget.canRemoveHoleRing,
                    onRemoveVertex: _removeVertexCallback(),
                    canRemoveVertex: widget.canRemoveVertex,
                    onDeleteFeature: _deleteEditingFeatureCallback(),
                  ),
                ] else
                  SizedBox(height: safeBottom + kMapContextCardBottomInset),
              ],
            ),
          ),
        ),

        if (showEditingPill)
          Positioned(
            top: safeTop + 8,
            left: 72,
            right: 72,
            child: Center(
              child: _EditingContextPill(label: widget.editingFieldName!),
            ),
          ),

        // 2. Basemap + botão de localização (canto superior direito)
        Positioned(
          top: safeTop + kMapTopControlsTopInset,
          right: kMapTopControlsRightInset,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.drawingState != DrawingState.editing) ...[
                _BasemapToggleButton(activeColor: activeColor),
                const SizedBox(width: kMapTopControlsButtonSpacing),
                _PinsToggleButton(activeColor: activeColor),
                const SizedBox(width: kMapTopControlsButtonSpacing),
              ],
              // Botão de Localização com 3 estados
              _LocationButton(
                onCenterUser: widget.onCenterUser,
                onLocationModeChanged: widget.onLocationModeChanged,
                activeColor: activeColor,
              ),
            ],
          ),
        ),
        if ((widget.measurementAreaHa > 0 ||
                widget.measurementPerimeterKm > 0) &&
            !_showsBottomDrawingToolbar)
          Positioned(
            top: safeTop + 56,
            left: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _FieldMeasurementCard(
                  areaHa: widget.measurementAreaHa,
                  areaUnit: areaUnit,
                  showDetails: _showMeasurementDetails,
                  onAreaUnit: (u) =>
                      ref.read(areaDisplayUnitProvider.notifier).setUnit(u),
                  onToggleDetails: () {
                    setState(() {
                      _showMeasurementDetails = !_showMeasurementDetails;
                    });
                  },
                ),
                if (_showMeasurementDetails) ...[
                  const SizedBox(height: 8),
                  _MeasurementDetailsCard(
                    perimeterKm: widget.measurementPerimeterKm,
                    azimuthDeg: widget.measurementAzimuthDeg,
                    gpsAccuracyM: widget.gpsAccuracyM,
                    distanceUnit: distanceUnit,
                    onDistanceUnit: (u) => ref
                        .read(distanceDisplayUnitProvider.notifier)
                        .setUnit(u),
                  ),
                ],
              ],
            ),
          ),

        // 3. Coluna de ações verticais (direita) — posição travada (REGRA-MAP-CHROME-1).
        // Não reage ao sheet: evita “pulo” ao arrastar detent ou retomar o app.
        Positioned(
          right: kMapActionColumnRightInset,
          bottom:
              kMapActionColumnBottomInset +
              safeBottom +
              (widget.isDrawMode ? kMapActionColumnDrawModeCompensation : 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _MapToolsFab(
                isActive: widget.isDrawMode && !widget.isCampoTestArmed,
                enabled: widget.drawingState != DrawingState.editing,
                activeColor: activeColor,
                onTap: widget.onOpenMapTools,
                onLongPress: widget.onLongPressMapTools,
              ),
              if (!_hidesCheckInForDrawing && widget.showCheckInAction) ...[
                const SizedBox(height: kMapActionColumnSpacingAboveCheckIn),
                _MapActionButton(
                  buttonKey: const Key('map_control_check_in'),
                  icon: SFIcons.checkCircle,
                  label: 'Check-in',
                  isActive: widget.isCheckInActive,
                  activeColor: activeColor,
                  onTap: () => widget.onTabSelected(3, 'Button_CheckIn'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MapActionButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isActive;
  final Color activeColor;
  final Key? buttonKey;

  const _MapActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.activeColor,
    this.buttonKey,
    this.isActive = false,
  });

  @override
  State<_MapActionButton> createState() => _MapActionButtonState();
}

class _MapActionButtonState extends State<_MapActionButton> {
  Timer? _labelTimer;
  bool _showLabel = false;

  @override
  void dispose() {
    _labelTimer?.cancel();
    super.dispose();
  }

  void _showTemporaryLabel() {
    _labelTimer?.cancel();
    setState(() => _showLabel = true);
    _labelTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() => _showLabel = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MapButtonLabel(text: widget.label, isVisible: _showLabel),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: widget.label,
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onTap();
            },
            onLongPress: _showTemporaryLabel,
            behavior: HitTestBehavior.opaque,
            child: Container(
              key: widget.buttonKey,
              width: kMapActionColumnButtonSize,
              height: kMapActionColumnButtonSize,
              decoration: map3dButtonDecoration(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                widget.icon,
                size: 22,
                color: widget.isActive
                    ? widget.activeColor
                    : Colors.grey.shade600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MapToolsFab extends StatelessWidget {
  final bool isActive;
  final bool enabled;
  final Color activeColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _MapToolsFab({
    required this.isActive,
    this.enabled = true,
    required this.activeColor,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Desenho',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        onLongPress: enabled && onLongPress != null
            ? () {
                HapticFeedback.mediumImpact();
                onLongPress!();
              }
            : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: enabled ? 1 : 0.45,
          child: AnimatedContainer(
            key: const Key('map_control_layers_btn'),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: kMapActionColumnButtonSize,
            height: kMapActionColumnButtonSize,
            decoration: map3dButtonDecoration(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              SFIcons.edit,
              color: isActive ? activeColor : Colors.grey.shade600,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

class _MapButtonLabel extends StatelessWidget {
  final String text;
  final bool isVisible;

  const _MapButtonLabel({required this.text, required this.isVisible});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedSize(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        alignment: Alignment.centerRight,
        child: isVisible
            ? AnimatedOpacity(
                opacity: 1,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// Cicla Padrão → Satélite (MapTiler) → Satélite atualizado (INPE) no topo direito.
class _BasemapToggleButton extends ConsumerStatefulWidget {
  const _BasemapToggleButton({required this.activeColor});

  final Color activeColor;

  @override
  ConsumerState<_BasemapToggleButton> createState() =>
      _BasemapToggleButtonState();
}

class _BasemapToggleButtonState extends ConsumerState<_BasemapToggleButton> {
  Timer? _labelTimer;
  bool _showLabel = false;
  String _labelText = 'Mapa';
  final _stacLabels = InpeStacAcquisitionLabelService();
  String? _cerradoDateLabel;

  @override
  void initState() {
    super.initState();
    _loadCerradoDateLabel();
  }

  Future<void> _loadCerradoDateLabel() async {
    final label = await _stacLabels.cerradoAcquisitionLabel();
    if (mounted) setState(() => _cerradoDateLabel = label);
  }

  @override
  void dispose() {
    _labelTimer?.cancel();
    super.dispose();
  }

  void _showTemporaryLabel(String text) {
    _labelTimer?.cancel();
    setState(() {
      _labelText = text;
      _showLabel = true;
    });
    _labelTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _showLabel = false);
    });
  }

  String _shortLabelFor(LayerType layer) {
    return shortBasemapLayerLabel(
      layer,
      inpeAcquisitionPeriod: layer == LayerType.satelliteUpdated
          ? (_cerradoDateLabel ?? CerradoSatelliteOverlay.acquisitionLabel)
          : null,
    );
  }

  String _hintFor(LayerType layer) {
    switch (layer) {
      case LayerType.standard:
        return 'Mapa padrão';
      case LayerType.satellite:
        return 'Satélite MapTiler';
      case LayerType.satelliteUpdated:
        final dates =
            _cerradoDateLabel ?? CerradoSatelliteOverlay.acquisitionLabel;
        return 'INPE · composição trimestral · $dates / '
            '${BrazilSatelliteMosaicOverlay.acquisitionLabel}';
    }
  }

  IconData _iconFor(LayerType layer) {
    switch (layer) {
      case LayerType.standard:
        return SFIcons.mapOutlined;
      case LayerType.satellite:
        return SFIcons.satellite;
      case LayerType.satelliteUpdated:
        return SFIcons.layersFill;
    }
  }

  @override
  Widget build(BuildContext context) {
    final layer = ref.watch(activeLayerProvider);
    final isHighlighted = layer != LayerType.standard;
    final semanticsLabel = _hintFor(layer);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MapButtonLabel(text: _labelText, isVisible: _showLabel),
        const SizedBox(width: kMapTopControlsToggleLabelButtonGap),
        Semantics(
          button: true,
          label: semanticsLabel,
          child: _MapRoundToggleButton(
            buttonKey: const Key('map_control_basemap_toggle_btn'),
            icon: _iconFor(layer),
            iconColor: isHighlighted
                ? widget.activeColor
                : Colors.grey.shade600,
            isOn: isHighlighted,
            showSlash: false,
            onTap: () {
              HapticFeedback.selectionClick();
              final next = layer.cycleBasemapLayer();
              ref.read(activeLayerProvider.notifier).setLayer(next);
              _showTemporaryLabel(_shortLabelFor(next));
            },
            onLongPress: () => _showTemporaryLabel(_hintFor(layer)),
          ),
        ),
      ],
    );
  }
}

class _PinsToggleButton extends ConsumerStatefulWidget {
  const _PinsToggleButton({required this.activeColor});

  final Color activeColor;

  @override
  ConsumerState<_PinsToggleButton> createState() => _PinsToggleButtonState();
}

class _PinsToggleButtonState extends ConsumerState<_PinsToggleButton> {
  Timer? _labelTimer;
  bool _showLabel = false;
  String _labelText = 'Pinos';

  @override
  void dispose() {
    _labelTimer?.cancel();
    super.dispose();
  }

  void _showTemporaryLabel(String text) {
    _labelTimer?.cancel();
    setState(() {
      _labelText = text;
      _showLabel = true;
    });
    _labelTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _showLabel = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final showMarkers = ref.watch(showMarkersProvider);
    final hiddenCategories = ref.watch(hiddenOccurrenceCategoriesProvider);
    final partialFilter = showMarkers && hiddenCategories.isNotEmpty;
    final stateDescription = showMarkers
        ? (partialFilter
              ? 'Algumas categorias estão ocultas no mapa.'
              : 'Mostra marcadores de talhões, ocorrências e outros pinos.')
        : 'Oculta todos os pinos sobre o mapa.';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MapButtonLabel(text: _labelText, isVisible: _showLabel),
        const SizedBox(width: kMapTopControlsToggleLabelButtonGap),
        Semantics(
          button: true,
          label: 'Pinos no mapa',
          hint: stateDescription,
          child: _MapRoundToggleButton(
            buttonKey: const Key('map_control_pins_toggle_btn'),
            icon: SFIcons.pinFill,
            iconColor: showMarkers ? widget.activeColor : Colors.grey.shade600,
            isOn: showMarkers,
            showPartialFilter: partialFilter,
            onTap: () {
              HapticFeedback.selectionClick();
              ref.read(showMarkersProvider.notifier).toggle();
              final next = !showMarkers;
              _showTemporaryLabel(next ? 'Pinos' : 'Pinos ocultos');
            },
          ),
        ),
      ],
    );
  }
}

/// Botão circular do topo direito (basemap / localização).
/// Diferencia da coluna direita, que permanece quadrado com r=12.
class _MapRoundToggleButton extends StatelessWidget {
  const _MapRoundToggleButton({
    this.buttonKey,
    required this.icon,
    required this.iconColor,
    required this.isOn,
    this.showSlash,
    this.showPartialFilter = false,
    this.onTap,
    this.onLongPress,
  });

  final Key? buttonKey;
  final IconData icon;
  final Color iconColor;
  final bool isOn;

  /// Quando null, o risco segue `!isOn`. Offline da chuva passa `false`
  /// (`wifi_off` já comunica desligado).
  final bool? showSlash;
  final bool showPartialFilter;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final slash = showSlash ?? !isOn;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: Container(
        key: buttonKey,
        width: kMapActionColumnButtonSize,
        height: kMapActionColumnButtonSize,
        decoration: map3dButtonDecoration(circle: true),
        child: ClipOval(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 22, color: iconColor),
              if (slash) const Positioned.fill(child: _IconOffSlash()),
              if (showPartialFilter)
                const Positioned(
                  top: 5,
                  right: 5,
                  child: Icon(
                    Icons.circle,
                    key: Key('map_control_pins_partial_filter_badge'),
                    size: 8,
                    color: Color(0xFFE53935),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Risco diagonal SW→NE (estilo iOS mute) para estado desligado.
class _IconOffSlash extends StatelessWidget {
  const _IconOffSlash();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: CustomPaint(
        painter: _IconOffSlashPainter(),
        child: SizedBox.expand(),
      ),
    );
  }
}

class _IconOffSlashPainter extends CustomPainter {
  const _IconOffSlashPainter();

  static const _haloWidth = 3.5;
  static const _strokeWidth = 1.8;
  static const _strokeColor = Color(0xFF3A3A3C);

  @override
  void paint(Canvas canvas, Size size) {
    final inset = size.shortestSide * 0.22;
    final start = Offset(inset, size.height - inset);
    final end = Offset(size.width - inset, inset);

    final halo = Paint()
      ..color = Colors.white
      ..strokeWidth = _haloWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final stroke = Paint()
      ..color = _strokeColor
      ..strokeWidth = _strokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(start, end, halo);
    canvas.drawLine(start, end, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EditingContextPill extends StatelessWidget {
  const _EditingContextPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          'Editando: $label',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
