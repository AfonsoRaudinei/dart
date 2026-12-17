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
    with TickerProviderStateMixin {
  static const Duration _fadeInDuration = Duration(milliseconds: 280);
  static const Duration _fadeOutDuration = Duration(milliseconds: 320);

  late final AnimationController _visibility;
  late final Animation<double> _fadeOpacity;
  late final AnimationController _pulse;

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

    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    if (widget.visible) {
      _keepInTree = true;
      _visibility.value = 1;
      _pulse.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant MapLongPressHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      setState(() => _keepInTree = true);
      _visibility.forward(from: 0);
      _pulse.repeat();
    } else if (!widget.visible && oldWidget.visible) {
      _pulse.stop();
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
    _pulse.dispose();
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

    return Positioned.fill(
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _fadeOpacity,
          child: Align(
            alignment: const Alignment(0, -0.12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  key: const Key('map_long_press_hand'),
                  width: 88,
                  height: 128,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _TapRingsPainter(_pulse.value),
                        foregroundPainter: const _PointingHandPainter(),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: DecoratedBox(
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
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TapRingsPainter extends CustomPainter {
  final double t;

  const _TapRingsPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, 16);
    for (var i = 0; i < 3; i++) {
      final phase = (t + i / 3) % 1.0;
      final radius = 7 + phase * 26;
      final opacity = (1 - phase) * 0.55;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF1A1A1A).withValues(alpha: opacity),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TapRingsPainter oldDelegate) =>
      oldDelegate.t != t;
}

class _PointingHandPainter extends CustomPainter {
  const _PointingHandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final hand = _handPath();
    canvas.drawPath(
      hand,
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );
    canvas.drawPath(hand, Paint()..color = const Color(0xFFFFCCB0));
    canvas.drawPath(
      hand,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF1A1A1A),
    );

    final cuff = RRect.fromRectAndRadius(
      const Rect.fromLTWH(22, 96, 44, 22),
      const Radius.circular(4),
    );
    canvas.drawRRect(cuff, Paint()..color = Colors.white);
    canvas.drawRRect(
      cuff,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = const Color(0xFF1A1A1A),
    );
    canvas.drawRect(
      const Rect.fromLTWH(22, 103, 44, 8),
      Paint()..color = const Color(0xFF1A1A1A),
    );
  }

  Path _handPath() {
    final finger = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(33, 8, 20, 58),
          const Radius.circular(10),
        ),
      );
    final palm = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(20, 52, 50, 40),
          const Radius.circular(16),
        ),
      );
    final nubs = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(58, 46, 14, 18),
          const Radius.circular(7),
        ),
      )
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(62, 60, 12, 16),
          const Radius.circular(6),
        ),
      );
    final thumb = Path()
      ..moveTo(24, 62)
      ..quadraticBezierTo(4, 66, 8, 86)
      ..quadraticBezierTo(12, 100, 30, 90)
      ..quadraticBezierTo(34, 80, 30, 68)
      ..close();

    var hand = Path.combine(PathOperation.union, finger, palm);
    hand = Path.combine(PathOperation.union, hand, nubs);
    hand = Path.combine(PathOperation.union, hand, thumb);
    return hand;
  }

  @override
  bool shouldRepaint(covariant _PointingHandPainter oldDelegate) => false;
}
