import 'package:flutter/material.dart';

/// Pin do case publicado sem metal: ícone vermelho no mapa do autor.
///
/// O PNG tem fundo transparente e preenche o marcador de 40 px, o mesmo
/// círculo dos pins de ocorrência. Só o autor vê. Com metal, o pin de foto
/// permanece.
class MarketingSemMetalPin extends StatelessWidget {
  static const String assetPath = 'assets/images/marketing_pin_sem_metal.png';
  static const double size = 40;

  final VoidCallback? onTap;

  const MarketingSemMetalPin({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        label: 'Case com ícone vermelho no seu mapa',
        button: onTap != null,
        child: SizedBox(
          width: size,
          height: size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Image.asset(
              assetPath,
              width: size,
              height: size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    );
  }
}
