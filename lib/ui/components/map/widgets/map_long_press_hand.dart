import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Mão vetorial (dedo indicador) com ondas de pressão.
///
/// Desenhada em código: nítida em qualquer densidade, sem borda de recorte
/// e sem asset. Um ciclo = dedo desce, pressiona e solta, com ondas.
class MapLongPressHand extends StatefulWidget {
  const MapLongPressHand({super.key, this.size = 72});

  final double size;

  @override
  State<MapLongPressHand> createState() => _MapLongPressHandState();
}

class _MapLongPressHandState extends State<MapLongPressHand>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _loop,
        builder: (_, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: MapLongPressHandPainter(progress: _loop.value),
        ),
      ),
    );
  }
}

/// [progress] 0..1: 0–0.25 aproxima, 0.25–0.6 pressiona (ondas), resto solta.
class MapLongPressHandPainter extends CustomPainter {
  const MapLongPressHandPainter({required this.progress});

  final double progress;

  static const _skin = Color(0xFFFFD2B0);
  static const _skinShade = Color(0xFFF2B48C);
  static const _outline = Color(0xFF8A5A3C);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);

    // Ponto de toque (ponta do dedo) no espaço 100x100.
    const tip = Offset(40, 22);

    // Dedo desce até 5 unidades ao pressionar.
    final press = _pressDepth(progress);
    final dy = press * 5;

    _paintRipples(canvas, tip);

    canvas.save();
    canvas.translate(0, dy);
    _paintHand(canvas);
    canvas.restore();

    canvas.restore();
  }

  double _pressDepth(double t) {
    if (t < 0.2) return Curves.easeOut.transform(t / 0.2);
    if (t < 0.6) return 1;
    if (t < 0.75) return 1 - Curves.easeIn.transform((t - 0.6) / 0.15);
    return 0;
  }

  void _paintRipples(Canvas canvas, Offset tip) {
    if (progress < 0.2 || progress > 0.95) return;
    final t = ((progress - 0.2) / 0.75).clamp(0.0, 1.0);
    for (var i = 0; i < 2; i++) {
      final lt = ((t - i * 0.25) / 0.75).clamp(0.0, 1.0);
      if (lt <= 0) continue;
      final r = 6 + 22 * Curves.easeOut.transform(lt);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = Colors.white.withValues(alpha: 0.85 * (1 - lt));
      canvas.drawCircle(tip.translate(0, 4), r, paint);
    }
  }

  void _paintHand(Canvas canvas) {
    // Dedo + palma + 3 dedos dobrados, num único contorno suave.
    final p = Path()
      ..moveTo(34, 24)
      ..cubicTo(34, 17, 46, 17, 46, 24) // ponta arredondada
      ..lineTo(46, 52)
      ..cubicTo(50, 47, 57, 48, 58, 54) // nó do 2º dedo
      ..cubicTo(62, 50, 69, 52, 69, 58) // nó do 3º dedo
      ..cubicTo(73, 55, 80, 58, 79, 65) // nó do 4º dedo
      ..lineTo(79, 76)
      ..cubicTo(79, 90, 70, 96, 58, 96)
      ..lineTo(50, 96)
      ..cubicTo(42, 96, 36, 91, 32, 83)
      ..lineTo(24, 66)
      ..cubicTo(21, 60, 29, 56, 33, 61)
      ..lineTo(34, 63)
      ..close();

    // Sombra sutil para destacar no mapa.
    canvas.drawShadow(p.shift(const Offset(0, 1.5)), Colors.black, 3, true);

    canvas.drawPath(
      p,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_skin, _skinShade],
        ).createShader(const Rect.fromLTWH(24, 17, 56, 79)),
    );
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.8
        ..color = _outline,
    );

    // Vincos entre os dedos dobrados.
    final crease = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4
      ..color = _outline.withValues(alpha: 0.55);
    for (final x in [58.0, 69.0]) {
      canvas.drawLine(
        Offset(x, 55),
        Offset(x, 55 + math.sqrt(x) * 1.6),
        crease,
      );
    }
  }

  @override
  bool shouldRepaint(MapLongPressHandPainter old) => old.progress != progress;
}
