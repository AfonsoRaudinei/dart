import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../design/map_pin_appearance.dart';

/// Envolve um pino do mapa: sombra no chão e o pino flutuando acima dela.
///
/// A sombra marca o ponto exato. O `Marker` deve ter a altura [heightFor], o
/// alinhamento [alignmentFor] e `rotate: true`.
class FloatingMapPin extends StatefulWidget {
  const FloatingMapPin({
    super.key,
    required this.child,
    required this.bodyHeight,
    this.seed,
  });

  final Widget child;
  final double bodyHeight;

  /// Ponto do pino. Desencontra o balanço entre vizinhos e mantém juntos os
  /// pinos empilhados na mesma coordenada.
  final Object? seed;

  /// Espaço abaixo do pino para o vão e a sombra.
  static const double footer = 12;

  /// Quanto o pino sobe e desce.
  static const double travel = 5;

  /// Distância do centro da sombra até a base do marcador.
  static const double groundInset = 3;

  /// Uma subida e uma descida.
  static const Duration period = Duration(milliseconds: 3600);

  static double heightFor(double bodyHeight) => bodyHeight + footer;

  /// Coloca o centro da sombra sobre a coordenada (flutter_map 7).
  static Alignment alignmentFor(double markerHeight) =>
      Alignment(0, 1 - 2 * (heightAboveGround(markerHeight)) / markerHeight);

  /// Distância do topo do marcador até o ponto no chão.
  static double heightAboveGround(double markerHeight) =>
      markerHeight - groundInset;

  @override
  State<FloatingMapPin> createState() => _FloatingMapPinState();
}

class _FloatingMapPinState extends State<FloatingMapPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: FloatingMapPin.period,
    value: _restValue,
  );
  late final Animation<double> _lift = _controller.drive(const _Bob());

  /// Meio do curso.
  static const double _restValue = 0.25;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate =
        MapPinAppearance.animateOf(context) &&
        !MediaQuery.disableAnimationsOf(context);
    if (!animate) {
      _controller
        ..stop()
        ..value = _restValue;
    } else if (!_controller.isAnimating) {
      // A fase vem do relógio, não de quando o pino entrou na tela.
      final cycle = FloatingMapPin.period.inMicroseconds;
      final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
      final offset = (widget.seed.hashCode % 997) / 997;
      _controller.value = (now.inMicroseconds % cycle / cycle + offset) % 1;
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _GroundShadowPainter(_lift),
        child: Align(
          alignment: Alignment.topCenter,
          child: AnimatedBuilder(
            animation: _lift,
            // O pino não é repintado a cada quadro, só movido.
            child: RepaintBoundary(
              child: SizedBox(height: widget.bodyHeight, child: widget.child),
            ),
            builder: (context, child) => Transform.translate(
              offset: Offset(0, (1 - _lift.value) * FloatingMapPin.travel),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Vai e volta suave: 0 embaixo, 1 no alto.
class _Bob extends Animatable<double> {
  const _Bob();

  @override
  double transform(double t) => (1 - math.cos(2 * math.pi * t)) / 2;
}

class _GroundShadowPainter extends CustomPainter {
  _GroundShadowPainter(this.lift) : super(repaint: lift);

  final Animation<double> lift;

  @override
  void paint(Canvas canvas, Size size) {
    // Pino no alto: sombra menor e mais clara.
    final height = lift.value;
    final center = Offset(
      size.width / 2,
      size.height - FloatingMapPin.groundInset,
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 24 - 7 * height, height: 6),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.46 - 0.16 * height)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
  }

  // A sombra não recebe toque: o mapa continua respondendo ali.
  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_GroundShadowPainter old) => old.lift != lift;
}
