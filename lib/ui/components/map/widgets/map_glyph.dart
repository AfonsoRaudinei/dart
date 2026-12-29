import 'package:flutter/material.dart';

/// Glifo dos botões do mapa com gradiente sutil (claro no alto, escuro embaixo),
/// na mesma família do emblema das Configurações. Só pinta o ícone; a placa em
/// relevo continua sendo `map3dButtonDecoration`.
class MapGlyph extends StatelessWidget {
  const MapGlyph(this.icon, {super.key, required this.color, this.size = 22});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hsl = HSLColor.fromColor(color);
    final light = hsl
        .withLightness((hsl.lightness + 0.12).clamp(0.0, 1.0))
        .toColor();
    final deep = hsl
        .withLightness((hsl.lightness - 0.12).clamp(0.0, 1.0))
        .toColor();
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [light, deep],
      ).createShader(rect),
      child: Icon(icon, size: size, color: Colors.white),
    );
  }
}
