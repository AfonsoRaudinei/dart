import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../domain/enums/plano_marketing.dart';

/// Moldura minimalista no sheet de case (pin no mapa), por plano Bronze / Prata / Ouro.
class MarketingCaseTierSheetBorder extends StatelessWidget {
  const MarketingCaseTierSheetBorder({
    super.key,
    required this.tier,
    required this.topRadius,
    required this.child,
  });

  final PlanoMarketing tier;
  final double topRadius;
  final Widget child;

  /// Testes desligam só a animação da moldura (carrossel do sheet segue com ticker).
  @visibleForTesting
  static bool debugFreezeBorderAnimation = false;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: _TierSheetBorderAnimatedLayer(
              tier: tier,
              topRadius: topRadius,
              animate: !debugFreezeBorderAnimation,
            ),
          ),
        ),
      ],
    );
  }
}

class _TierSheetBorderAnimatedLayer extends StatefulWidget {
  const _TierSheetBorderAnimatedLayer({
    required this.tier,
    required this.topRadius,
    required this.animate,
  });

  final PlanoMarketing tier;
  final double topRadius;
  final bool animate;

  @override
  State<_TierSheetBorderAnimatedLayer> createState() =>
      _TierSheetBorderAnimatedLayerState();
}

class _TierSheetBorderAnimatedLayerState extends State<_TierSheetBorderAnimatedLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _TierSheetBorderAnimatedLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate == widget.animate) return;
    if (widget.animate) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _TierSheetBorderPainter(
            tier: widget.tier,
            progress: widget.animate ? _controller.value : 0,
            topRadius: widget.topRadius,
          ),
        );
      },
    );
  }
}

class _TierPalette {
  const _TierPalette({
    required this.gradient,
    required this.sparkle,
    required this.sparkleStrength,
  });

  final List<Color> gradient;
  final Color sparkle;
  final double sparkleStrength;
}

_TierPalette _paletteFor(PlanoMarketing tier) {
  return switch (tier) {
    PlanoMarketing.ouro => const _TierPalette(
      gradient: [
        Color(0x66FFD700),
        Color(0xE6FFD700),
        Color(0xFFFFF4C2),
        Color(0x99FFC107),
        Color(0x66FFD700),
      ],
      sparkle: Color(0xFFFFF8DC),
      sparkleStrength: 0.55,
    ),
    PlanoMarketing.prata => const _TierPalette(
      gradient: [
        Color(0x669EA9B2),
        Color(0xE6C0C0C0),
        Color(0xFFF5F5F5),
        Color(0x99A8B4BD),
        Color(0x669EA9B2),
      ],
      sparkle: Color(0xFFF8F9FA),
      sparkleStrength: 0.35,
    ),
    PlanoMarketing.bronze => const _TierPalette(
      gradient: [
        Color(0x66CD7F32),
        Color(0xE6CD7F32),
        Color(0xFFE8C49A),
        Color(0x99A0522D),
        Color(0x66CD7F32),
      ],
      sparkle: Color(0xFFFFE4C4),
      sparkleStrength: 0.35,
    ),
  };
}

class _TierSheetBorderPainter extends CustomPainter {
  _TierSheetBorderPainter({
    required this.tier,
    required this.progress,
    required this.topRadius,
  });

  final PlanoMarketing tier;
  final double progress;
  final double topRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final palette = _paletteFor(tier);
    final rrect = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, size.width, size.height),
      topLeft: Radius.circular(topRadius),
      topRight: Radius.circular(topRadius),
    );

    final sweep = SweepGradient(
      startAngle: progress * 2 * math.pi,
      colors: palette.gradient,
      stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
    );

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..shader = sweep.createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawRRect(rrect, borderPaint);

    if (palette.sparkleStrength <= 0) return;

    final sparklePaint = Paint()..style = PaintingStyle.fill;
    final seeds = <Offset>[
      Offset(size.width * 0.18, topRadius + 4),
      Offset(size.width * 0.52, 6),
      Offset(size.width * 0.84, topRadius + 8),
      Offset(size.width * 0.35, 14),
    ];
    for (var i = 0; i < seeds.length; i++) {
      final phase = (progress + i * 0.21) % 1.0;
      final alpha =
          (math.sin(phase * 2 * math.pi) * 0.5 + 0.5) * palette.sparkleStrength;
      sparklePaint.color = palette.sparkle.withValues(alpha: alpha);
      canvas.drawCircle(seeds[i], 1.1 + (i.isEven ? 0.2 : 0), sparklePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TierSheetBorderPainter oldDelegate) {
    return oldDelegate.tier != tier ||
        oldDelegate.progress != progress ||
        oldDelegate.topRadius != topRadius;
  }
}