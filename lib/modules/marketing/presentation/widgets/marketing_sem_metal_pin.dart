import 'package:flutter/material.dart';

/// Pin do case publicado sem metal: categoria Resultado no mapa do autor.
///
/// Asset no mesmo enquadramento dos ícones de categoria no mapa (círculo com
/// badge, canvas quadrado transparente). Só o autor vê.
class MarketingSemMetalPin extends StatelessWidget {
  static const String assetPath = 'assets/images/marketing_pin_sem_metal.png';

  /// Mesma área do [OccurrencePinGenerator.pinSize] + folga para o badge.
  static const double size = 48;

  final VoidCallback? onTap;

  const MarketingSemMetalPin({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        label: 'Case com troféu no seu mapa',
        button: onTap != null,
        child: SizedBox(
          width: size,
          height: size,
          child: Image.asset(
            assetPath,
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}