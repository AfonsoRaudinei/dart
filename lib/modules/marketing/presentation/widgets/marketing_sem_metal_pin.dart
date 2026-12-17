import 'package:flutter/material.dart';

/// Pin do case publicado sem metal: ícone de megafone recortado.
///
/// O PNG tem fundo transparente e preenche o marcador de 48 px, sem
/// quadrado nem disco branco. Só o autor vê este pin.
class MarketingSemMetalPin extends StatelessWidget {
  static const String assetPath = 'assets/images/marketing_pin_sem_metal.png';
  static const double size = 48;

  final VoidCallback? onTap;

  const MarketingSemMetalPin({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        label: 'Case só no seu mapa',
        button: onTap != null,
        child: SizedBox(
          width: size,
          height: size,
          child: Image.asset(
            assetPath,
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    );
  }
}
