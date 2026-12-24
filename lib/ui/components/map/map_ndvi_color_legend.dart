import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_color_class.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_spectral_colormap.dart';

/// Faixa compacta das cinco classes do índice espectral ativo, ao lado do raster.
class MapNdviColorLegend extends ConsumerStatefulWidget {
  const MapNdviColorLegend({
    super.key,
    this.labelsToTheRight = true,
    this.refined = false,
    this.spectralIndex,
  });

  /// Texto à direita dos blocos. No mapa isso é a legenda à esquerda do raster.
  final bool labelsToTheRight;

  /// Imagem do plano Ouro (só NDVI): a faixa 0,2 a 0,4 tem outra cor.
  final bool refined;

  /// Quando null, lê [mapNdviSpectralIndexProvider].
  final NdviSpectralIndex? spectralIndex;

  static const double swatchWidth = 16;
  static const double blockHeight = 20;
  static const double verticalPadding = 4;

  /// Altura da faixa recolhida, usada para centralizar no polígono.
  static const double stripHeight = blockHeight * 5 + verticalPadding * 2;

  @override
  ConsumerState<MapNdviColorLegend> createState() => _MapNdviColorLegendState();
}

class _MapNdviColorLegendState extends ConsumerState<MapNdviColorLegend> {
  static const double _dragThreshold = 8;

  bool _open = false;
  double _drag = 0;
  bool _dragToggled = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final NdviSpectralIndex index =
        widget.spectralIndex ?? ref.watch(mapNdviSpectralIndexProvider);
    final refined = widget.refined && index == NdviSpectralIndex.ndvi;
    final classes = ndviSpectralColormapClasses(index, refined: refined);

    final swatches = _NdviLegendSwatches(classes: classes, refined: refined);
    final labels = _open
        ? _NdviLegendLabels(
            classes: classes,
            refined: refined,
            againstSwatchesOnTheRight: !widget.labelsToTheRight,
          )
        : null;
    return GestureDetector(
      key: const Key('map_ndvi_legend'),
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      onHorizontalDragStart: (_) {
        _drag = 0;
        _dragToggled = false;
      },
      onHorizontalDragUpdate: (details) {
        if (_dragToggled) return;
        _drag += details.delta.dx;
        if (_drag.abs() < _dragThreshold) return;
        _dragToggled = true;
        _toggle();
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xE6FFFFFF),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0x1F000000)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 1,
            vertical: MapNdviColorLegend.verticalPadding,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: widget.labelsToTheRight
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (!widget.labelsToTheRight && labels != null) labels,
                  swatches,
                  if (widget.labelsToTheRight && labels != null) labels,
                ],
              ),
              if (_open)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ndviSpectralDimensionLabel(index),
                        maxLines: 1,
                        style: const TextStyle(
                          color: Color(0xFF1D1D1F),
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        kNdviCloudLegendLabel,
                        maxLines: 1,
                        style: TextStyle(
                          color: Color(0xFF55555A),
                          fontSize: 9,
                          fontWeight: FontWeight.w500,
                          height: 1,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NdviLegendSwatches extends StatelessWidget {
  const _NdviLegendSwatches({
    required this.classes,
    required this.refined,
  });

  final List<NdviSpectralColorClass> classes;
  final bool refined;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in classes)
          _NdviLegendSwatch(
            key: Key('map_ndvi_legend_swatch_${item.key}'),
            color: Color(item.colorArgb(refined: refined)),
          ),
      ],
    );
  }
}

class _NdviLegendSwatch extends StatelessWidget {
  const _NdviLegendSwatch({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: MapNdviColorLegend.swatchWidth,
      height: MapNdviColorLegend.blockHeight,
      child: CustomPaint(painter: _NdviLeafPainter(color)),
    );
  }
}

/// Folha da classe: ponta afilada no topo, laterais convexas, base circular e
/// nervura central mais escura que afina em direção à ponta.
class _NdviLeafPainter extends CustomPainter {
  const _NdviLeafPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    const pad = 1.0;
    final top = pad;
    final left = pad;
    final right = w - pad;
    final widest = h * 0.62;
    final r = (right - left) / 2;
    final base = widest + r;
    const k = 0.55;

    final leaf = Path()
      ..moveTo(cx, top)
      ..cubicTo(cx + w * 0.16, h * 0.20, right, h * 0.40, right, widest)
      ..cubicTo(right, widest + r * k, cx + r * k, base, cx, base)
      ..cubicTo(cx - r * k, base, left, widest + r * k, left, widest)
      ..cubicTo(left, h * 0.40, cx - w * 0.16, h * 0.20, cx, top)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );

    final hsl = HSLColor.fromColor(color);
    final vein = hsl
        .withLightness((hsl.lightness * 0.75).clamp(0.0, 1.0))
        .toColor();
    final veinTop = h * 0.35;
    const half = 0.35;
    final veinPath = Path()
      ..moveTo(cx, veinTop)
      ..lineTo(cx + half, base)
      ..lineTo(cx - half, base)
      ..close();
    canvas.drawPath(
      veinPath,
      Paint()
        ..color = vein
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_NdviLeafPainter old) => old.color != color;
}

class _NdviLegendLabels extends StatelessWidget {
  const _NdviLegendLabels({
    required this.classes,
    required this.refined,
    required this.againstSwatchesOnTheRight,
  });

  final List<NdviSpectralColorClass> classes;
  final bool refined;
  final bool againstSwatchesOnTheRight;

  @override
  Widget build(BuildContext context) {
    final align = againstSwatchesOnTheRight
        ? Alignment.centerRight
        : Alignment.centerLeft;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: againstSwatchesOnTheRight
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          for (final item in classes)
            _NdviLegendLabel(item, align: align),
        ],
      ),
    );
  }
}

class _NdviLegendLabel extends StatelessWidget {
  const _NdviLegendLabel(this.item, {required this.align});

  final NdviSpectralColorClass item;
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MapNdviColorLegend.blockHeight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: align,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: align == Alignment.centerRight
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(
              item.label,
              maxLines: 1,
              style: const TextStyle(
                color: Color(0xFF1D1D1F),
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
            Text(
              item.range,
              maxLines: 1,
              style: const TextStyle(
                color: Color(0xFF55555A),
                fontSize: 9,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}