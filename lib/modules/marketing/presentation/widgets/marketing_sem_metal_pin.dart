import 'package:flutter/material.dart';

/// Pin do case publicado sem metal: troféu categoria no mapa do autor.
///
/// Mesmo envelope dos pins de ocorrência ([OccurrencePinGenerator.pinSize],
/// borda branca 2,5 px, sombra). Só o autor vê. Com metal, o pin de foto permanece.
class MarketingSemMetalPin extends StatelessWidget {
  static const String assetPath = 'assets/images/marketing_pin_sem_metal.png';

  /// Alinhado a [OccurrencePinGenerator.pinSize] em `occurrence_pins.dart`.
  static const double size = 40;
  static const double _borderWidth = 2.5;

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
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: _borderWidth),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                assetPath,
                width: size,
                height: size,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
              ),
            ),
          ),
        ),
      ),
    );
  }
}