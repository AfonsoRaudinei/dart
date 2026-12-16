import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Moldura dourada minimalista para o sheet de case Ouro (pin no mapa).
class MarketingCaseOuroSheetBorder extends StatefulWidget {
  const MarketingCaseOuroSheetBorder({
    super.key,
    required this.topRadius,
    required this.child,
  });

  final double topRadius;
  final Widget child;

  @override
  State<MarketingCaseOuroSheetBorder> createState() =>
      _MarketingCaseOuroSheetBorderState();
}

class _MarketingCaseOuroSheetBorderState extends State<MarketingCaseOuroSheetBorder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.topRadius;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          foregroundPainter: _OuroSheetBorderPainter(
            progress: _controller.value,
            topRadius: radius,
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _OuroSheetBorderPainter extends CustomPainter {
  _OuroSheetBorderPainter({
    required this.progress,
    required this.topRadius,
  });

  final double progress;
  final double topRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, size.width, size.height),
      topLeft: Radius.circular(topRadius),
      topRight: Radius.circular(topRadius),
    );

    final sweep = SweepGradient(
      startAngle: progress * 2 * math.pi,
      colors: const [
        Color(0x66FFD700),
        Color(0xE6FFD700),
        Color(0xFFFFF4C2),
        Color(0x99FFC107),
        Color(0x66FFD700),
      ],
      stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
    );

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..shader = sweep.createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawRRect(rrect, borderPaint);

    final sparklePaint = Paint()..style = PaintingStyle.fill;
    final seeds = <Offset>[
      Offset(size.width * 0.18, topRadius + 4),
      Offset(size.width * 0.52, 6),
      Offset(size.width * 0.84, topRadius + 8),
      Offset(size.width * 0.35, 14),
    ];
    for (var i = 0; i < seeds.length; i++) {
      final phase = (progress + i * 0.21) % 1.0;
      final alpha = (math.sin(phase * 2 * math.pi) * 0.5 + 0.5) * 0.55;
      sparklePaint.color = _sparkleColor.withValues(alpha: alpha);
      canvas.drawCircle(seeds[i], 1.1 + (i.isEven ? 0.2 : 0), sparklePaint);
    }
  }

  static const Color _sparkleColor = Color(0xFFFFF8DC);

  @override
  bool shouldRepaint(covariant _OuroSheetBorderPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.topRadius != topRadius;
  }
}