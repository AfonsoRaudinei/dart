import 'package:flutter/material.dart';

/// Pin do case publicado sem metal: ícone de megafone recortado em círculo.
///
/// O arquivo de origem tem fundo branco quadrado; o recorte impede que o
/// quadrado apareça no mapa. Só o autor vê este pin.
class MarketingSemMetalPin extends StatelessWidget {
  static const String assetPath = 'assets/images/marketing_pin_sem_metal.jpg';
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
          child: ClipOval(
            child: Image.asset(
              assetPath,
              width: size,
              height: size,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    );
  }
}
