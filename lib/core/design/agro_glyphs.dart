import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Desenhos de campo das categorias de ocorrência, em grade 24x24.
///
/// Desenhados para o SoloForte (não vêm de biblioteca de ícones).
enum AgroGlyph {
  doenca,
  insetos,
  daninhas,
  nutrientes,
  agua,
  amostraSolo,
  plantio,
  nodulos,
  areaVisitada,
}

/// Pinta um [AgroGlyph] numa cor só, no tamanho pedido.
class AgroGlyphIcon extends StatelessWidget {
  const AgroGlyphIcon({
    super.key,
    required this.glyph,
    required this.size,
    required this.color,
  });

  final AgroGlyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _AgroGlyphPainter(glyph, color),
    );
  }
}

class _AgroGlyphPainter extends CustomPainter {
  const _AgroGlyphPainter(this.glyph, this.color);

  final AgroGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final data = _glyphs[glyph]!;
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    if (data.rotationDegrees != 0) {
      canvas.translate(12, 12);
      canvas.rotate(data.rotationDegrees * math.pi / 180);
      canvas.translate(-12, -12);
    }
    final paint = Paint()
      ..isAntiAlias = true
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final shape in data.shapes) {
      final strokeWidth = shape.strokeWidth;
      paint.style = strokeWidth == null
          ? PaintingStyle.fill
          : PaintingStyle.stroke;
      paint.strokeWidth = strokeWidth ?? 0;
      canvas.drawPath(shape.path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AgroGlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

class _Glyph {
  const _Glyph(this.shapes, {this.rotationDegrees = 0});

  final List<_Shape> shapes;
  final double rotationDegrees;
}

class _Shape {
  const _Shape(this.path, {this.strokeWidth});

  final Path path;
  final double? strokeWidth;
}

final Map<AgroGlyph, _Glyph> _glyphs = {
  AgroGlyph.doenca: _Glyph([
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(21.5, 2.5)
        ..cubicTo(11, 2, 3.5, 7, 3.5, 14.2)
        ..cubicTo(3.5, 15.9, 4, 17.3, 4.8, 18.5)
        ..lineTo(2.3, 21)
        ..lineTo(3.7, 22.4)
        ..lineTo(6.2, 19.9)
        ..cubicTo(7.4, 20.7, 8.8, 21.2, 10.5, 21.2)
        ..cubicTo(17.7, 21.2, 22, 13.5, 21.5, 2.5)
        ..close()
        ..moveTo(13.3, 7.6)
        ..arcToPoint(
          const Offset(17.9, 7.6),
          radius: const Radius.circular(2.3),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(13.3, 7.6),
          radius: const Radius.circular(2.3),
          largeArc: true,
          clockwise: false,
        )
        ..close()
        ..moveTo(7, 13.2)
        ..arcToPoint(
          const Offset(12.2, 13.2),
          radius: const Radius.circular(2.6),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(7, 13.2),
          radius: const Radius.circular(2.6),
          largeArc: true,
          clockwise: false,
        )
        ..close()
        ..moveTo(13.7, 14.6)
        ..arcToPoint(
          const Offset(16.7, 14.6),
          radius: const Radius.circular(1.5),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(13.7, 14.6),
          radius: const Radius.circular(1.5),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
  ]),
  AgroGlyph.insetos: _Glyph([
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(1.1, 17.6)
        ..arcToPoint(
          const Offset(6.1, 17.6),
          radius: const Radius.circular(2.5),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(1.1, 17.6),
          radius: const Radius.circular(2.5),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(3.9, 13.8)
        ..arcToPoint(
          const Offset(9.3, 13.8),
          radius: const Radius.circular(2.7),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(3.9, 13.8),
          radius: const Radius.circular(2.7),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(7.9, 11.6)
        ..arcToPoint(
          const Offset(13.5, 11.6),
          radius: const Radius.circular(2.8),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(7.9, 11.6),
          radius: const Radius.circular(2.8),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(12.4, 12.2)
        ..arcToPoint(
          const Offset(18, 12.2),
          radius: const Radius.circular(2.8),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(12.4, 12.2),
          radius: const Radius.circular(2.8),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(15.7, 15.2)
        ..arcToPoint(
          const Offset(22.7, 15.2),
          radius: const Radius.circular(3.5),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(15.7, 15.2),
          radius: const Radius.circular(3.5),
          largeArc: true,
          clockwise: false,
        )
        ..close()
        ..moveTo(19.4, 14.3)
        ..arcToPoint(
          const Offset(21.2, 14.3),
          radius: const Radius.circular(0.9),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(19.4, 14.3),
          radius: const Radius.circular(0.9),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..moveTo(19, 11.6)
        ..lineTo(17.6, 7.6)
        ..moveTo(21.3, 12.4)
        ..lineTo(22.6, 9),
      strokeWidth: 1.5,
    ),
    _Shape(
      Path()
        ..moveTo(3.4, 20.6)
        ..lineTo(3.4, 21.8)
        ..moveTo(8.2, 17)
        ..lineTo(8.2, 19.2)
        ..moveTo(12.4, 15)
        ..lineTo(12.4, 17.4)
        ..moveTo(16.4, 15.6)
        ..lineTo(16.1, 18),
      strokeWidth: 1.6,
    ),
  ]),
  AgroGlyph.daninhas: _Glyph([
    _Shape(
      Path()
        ..moveTo(10, 22)
        ..cubicTo(9.5, 16, 6.5, 12.5, 1.5, 11.5)
        ..cubicTo(4.5, 15, 5.5, 18, 6, 22)
        ..close()
        ..moveTo(14, 22)
        ..cubicTo(14.5, 16, 17.5, 12.5, 22.5, 11.5)
        ..cubicTo(19.5, 15, 18.5, 18, 18, 22)
        ..close()
        ..moveTo(10.5, 22)
        ..cubicTo(10.5, 17.5, 10, 14.5, 8.5, 11)
        ..cubicTo(11.5, 13, 13.3, 16.5, 13.5, 22)
        ..close(),
    ),
    _Shape(
      Path()
        ..moveTo(12.5, 21)
        ..cubicTo(12.5, 14, 13, 9, 16.5, 4)
        ..moveTo(11, 14)
        ..cubicTo(10, 9, 8.5, 6.5, 6, 5),
      strokeWidth: 1.7,
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(15.3, 3)
        ..arcToPoint(
          const Offset(19.1, 3),
          radius: const Radius.circular(1.9),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(15.3, 3),
          radius: const Radius.circular(1.9),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(18.1, 5.4)
        ..arcToPoint(
          const Offset(21.1, 5.4),
          radius: const Radius.circular(1.5),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(18.1, 5.4),
          radius: const Radius.circular(1.5),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(13.3, 3.6)
        ..arcToPoint(
          const Offset(15.9, 3.6),
          radius: const Radius.circular(1.3),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(13.3, 3.6),
          radius: const Radius.circular(1.3),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(3.6, 4.4)
        ..arcToPoint(
          const Offset(7.2, 4.4),
          radius: const Radius.circular(1.8),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(3.6, 4.4),
          radius: const Radius.circular(1.8),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(2.1, 6.8)
        ..arcToPoint(
          const Offset(4.7, 6.8),
          radius: const Radius.circular(1.3),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(2.1, 6.8),
          radius: const Radius.circular(1.3),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(7.2, 3.4)
        ..arcToPoint(
          const Offset(9.6, 3.4),
          radius: const Radius.circular(1.2),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(7.2, 3.4),
          radius: const Radius.circular(1.2),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
  ]),
  AgroGlyph.nutrientes: _Glyph([
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(11.2, 2)
        ..cubicTo(6, 5.5, 3.5, 9.4, 3.5, 13.4)
        ..cubicTo(3.5, 17.7, 6.7, 20.9, 11.2, 21.3)
        ..close(),
    ),
    _Shape(
      Path()
        ..moveTo(12.8, 2.9)
        ..cubicTo(17.4, 6.2, 19.7, 9.8, 19.7, 13.4)
        ..cubicTo(19.7, 17, 17.1, 19.8, 12.8, 20.3),
      strokeWidth: 1.7,
    ),
    _Shape(
      Path()
        ..moveTo(12.6, 9.2)
        ..lineTo(15.8, 7.2)
        ..moveTo(12.6, 14)
        ..lineTo(17.2, 11.4),
      strokeWidth: 1.4,
    ),
    _Shape(
      Path()
        ..moveTo(12, 3)
        ..lineTo(12, 23),
      strokeWidth: 1.6,
    ),
  ]),
  AgroGlyph.agua: _Glyph([
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(12, 1.5)
        ..cubicTo(9, 5.3, 6.5, 8.4, 6.5, 11.2)
        ..arcToPoint(
          const Offset(17.5, 11.2),
          radius: const Radius.circular(5.5),
          clockwise: false,
        )
        ..cubicTo(17.5, 8.4, 15, 5.3, 12, 1.5)
        ..close(),
    ),
    _Shape(
      Path()
        ..moveTo(2, 19.5)
        ..lineTo(8.5, 19.5)
        ..lineTo(10.3, 21.5)
        ..lineTo(12, 19)
        ..lineTo(14, 21.5)
        ..lineTo(15.8, 19.5)
        ..lineTo(22, 19.5),
      strokeWidth: 1.8,
    ),
  ]),
  AgroGlyph.amostraSolo: _Glyph([
    _Shape(
      Path()
        ..moveTo(5.5, 3.4)
        ..lineTo(18.5, 3.4),
      strokeWidth: 3.4,
    ),
    _Shape(
      Path()
        ..moveTo(12, 3.5)
        ..lineTo(12, 11.5),
      strokeWidth: 3,
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(8, 10)
        ..lineTo(16, 10)
        ..lineTo(15.2, 12.6)
        ..lineTo(16.5, 14)
        ..lineTo(14.7, 15.6)
        ..lineTo(15.6, 17.6)
        ..lineTo(12, 22.5)
        ..lineTo(8.4, 17.6)
        ..lineTo(9.3, 15.6)
        ..lineTo(7.5, 14)
        ..lineTo(8.8, 12.6)
        ..close(),
    ),
    _Shape(
      Path()
        ..moveTo(2, 16)
        ..lineTo(5, 16)
        ..moveTo(19, 16)
        ..lineTo(22, 16),
      strokeWidth: 2.6,
    ),
  ]),
  AgroGlyph.plantio: _Glyph([
    _Shape(
      Path()
        ..moveTo(10, 7)
        ..lineTo(11.6, 7)
        ..lineTo(9, 22)
        ..lineTo(2.5, 22)
        ..close()
        ..moveTo(12.4, 7)
        ..lineTo(14, 7)
        ..lineTo(21.5, 22)
        ..lineTo(15, 22)
        ..close()
        ..moveTo(7.4, 7.2)
        ..lineTo(8.8, 7)
        ..lineTo(2, 17.5)
        ..lineTo(2, 12.5)
        ..close()
        ..moveTo(15.2, 7)
        ..lineTo(16.6, 7.2)
        ..lineTo(22, 12.5)
        ..lineTo(22, 17.5)
        ..close(),
    ),
    _Shape(
      Path()
        ..moveTo(2.5, 3.5)
        ..lineTo(21.5, 3.5),
      strokeWidth: 2.6,
    ),
  ]),
  AgroGlyph.nodulos: _Glyph([
    _Shape(
      Path()
        ..moveTo(12, 2)
        ..lineTo(12, 22)
        ..moveTo(12, 8)
        ..lineTo(7, 12.5)
        ..moveTo(12, 12)
        ..lineTo(17, 16),
      strokeWidth: 2.2,
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(2.9, 13)
        ..arcToPoint(
          const Offset(9.9, 13),
          radius: const Radius.circular(3.5),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(2.9, 13),
          radius: const Radius.circular(3.5),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(14, 16.6)
        ..arcToPoint(
          const Offset(21.2, 16.6),
          radius: const Radius.circular(3.6),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(14, 16.6),
          radius: const Radius.circular(3.6),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(9.6, 21)
        ..arcToPoint(
          const Offset(14.4, 21),
          radius: const Radius.circular(2.4),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(9.6, 21),
          radius: const Radius.circular(2.4),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(12.8, 6.6)
        ..arcToPoint(
          const Offset(18, 6.6),
          radius: const Radius.circular(2.6),
          largeArc: true,
          clockwise: false,
        )
        ..arcToPoint(
          const Offset(12.8, 6.6),
          radius: const Radius.circular(2.6),
          largeArc: true,
          clockwise: false,
        )
        ..close(),
    ),
  ]),
  AgroGlyph.areaVisitada: _Glyph([
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(12, 1.5)
        ..cubicTo(8.6, 1.5, 6.4, 4.3, 6.4, 8.1)
        ..cubicTo(6.4, 10.7, 7.4, 12.3, 7.6, 14.5)
        ..lineTo(16.4, 14.5)
        ..cubicTo(16.6, 12.3, 17.6, 10.7, 17.6, 8.1)
        ..cubicTo(17.6, 4.3, 15.4, 1.5, 12, 1.5)
        ..close()
        ..moveTo(9, 5.5)
        ..lineTo(15, 5.5)
        ..lineTo(15, 7)
        ..lineTo(9, 7)
        ..close()
        ..moveTo(8.5, 8.7)
        ..lineTo(15.5, 8.7)
        ..lineTo(15.5, 10.2)
        ..lineTo(8.5, 10.2)
        ..close()
        ..moveTo(9, 11.9)
        ..lineTo(15, 11.9)
        ..lineTo(15, 13.4)
        ..lineTo(9, 13.4)
        ..close(),
    ),
    _Shape(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(7.8, 16.4)
        ..lineTo(16.2, 16.4)
        ..lineTo(16.2, 18.7)
        ..cubicTo(16.2, 21, 14.5, 22.5, 12, 22.5)
        ..cubicTo(9.5, 22.5, 7.8, 21, 7.8, 18.7)
        ..close(),
    ),
  ], rotationDegrees: 16),
};
