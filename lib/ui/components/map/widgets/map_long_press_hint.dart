import 'package:flutter/material.dart';

import '../../../screens/map/utils/map_long_press_prefs.dart';

/// Mão permanente: toque longo no mapa para registrar ocorrência.
class MapLongPressHint extends StatefulWidget {
  final bool visible;

  const MapLongPressHint({super.key, required this.visible});

  @override
  State<MapLongPressHint> createState() => _MapLongPressHintState();
}

class _MapLongPressHintState extends State<MapLongPressHint>
    with SingleTickerProviderStateMixin {
  static const Duration _fadeInDuration = Duration(milliseconds: 280);
  static const Duration _fadeOutDuration = Duration(milliseconds: 320);
  static const double _handSize = 44;

  late final AnimationController _visibility;
  late final Animation<double> _fadeOpacity;

  bool _keepInTree = false;

  @override
  void initState() {
    super.initState();
    _visibility = AnimationController(
      vsync: this,
      duration: _fadeInDuration,
      reverseDuration: _fadeOutDuration,
    );
    _fadeOpacity = CurvedAnimation(
      parent: _visibility,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    if (widget.visible) {
      _keepInTree = true;
      _visibility.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant MapLongPressHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      setState(() => _keepInTree = true);
      _visibility.forward(from: 0);
    } else if (!widget.visible && oldWidget.visible) {
      _visibility.reverse().whenComplete(() {
        if (mounted && !widget.visible) {
          setState(() => _keepInTree = false);
        }
      });
    }
  }

  @override
  void dispose() {
    _visibility.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_keepInTree && !widget.visible) return const SizedBox.shrink();

    final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Colors.white,
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.25,
    );
    final cachePx = (_handSize * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(44, 176);

    return Positioned.fill(
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _fadeOpacity,
          child: Align(
            alignment: const Alignment(0, -0.12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/maozinha-clique-transparente.gif',
                  key: const Key('map_long_press_hand'),
                  width: _handSize,
                  height: _handSize,
                  cacheWidth: cachePx,
                  cacheHeight: cachePx,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                ),
                const SizedBox(height: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Text(
                      kMapLongPressHintMessage,
                      textAlign: TextAlign.center,
                      style: bodyStyle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}