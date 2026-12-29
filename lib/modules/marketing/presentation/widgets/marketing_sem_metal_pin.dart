import 'package:flutter/material.dart';
import '../../domain/enums/case_tipo.dart';

/// Pin do case publicado sem metal, só no mapa do autor.
///
/// Resultado usa o logo dourado (PNG transparente) sobre círculo branco. Avaliação (e o lado a lado da sessão
/// Avaliação) usa o megafone vermelho. Mesmo envelope das ocorrências:
/// 40 px, borda branca 2,5 px e sombra. Com metal, o pin de foto permanece.
class MarketingSemMetalPin extends StatelessWidget {
  static const String resultadoAssetPath =
      'assets/images/marketing_pin_resultado_logo.png';
  static const String avaliacaoAssetPath =
      'assets/images/marketing_pin_avaliacao.png';

  static const double size = 40;
  static const double _borderWidth = 2.5;
  static const double _logoPadding = 6;

  final CaseTipo tipo;
  final VoidCallback? onTap;

  const MarketingSemMetalPin({super.key, required this.tipo, this.onTap});

  static String assetPathFor(CaseTipo tipo) {
    switch (tipo) {
      case CaseTipo.resultado:
        return resultadoAssetPath;
      case CaseTipo.antesDepois:
      case CaseTipo.avaliacao:
        return avaliacaoAssetPath;
    }
  }

  static String semanticsLabelFor(CaseTipo tipo) {
    switch (tipo) {
      case CaseTipo.resultado:
        return 'Case de resultado com logo dourado no seu mapa';
      case CaseTipo.antesDepois:
      case CaseTipo.avaliacao:
        return 'Case de avaliação com ícone vermelho no seu mapa';
    }
  }

  @override
  Widget build(BuildContext context) {
    final assetPath = assetPathFor(tipo);
    final recorteCircular = tipo == CaseTipo.resultado;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        label: semanticsLabelFor(tipo),
        button: onTap != null,
        child: SizedBox(
          width: size,
          height: size,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // O logo é transparente: o fundo branco faz o dourado aparecer.
              color: recorteCircular ? Colors.white : null,
              border: recorteCircular
                  ? Border.all(color: Colors.white, width: _borderWidth)
                  : null,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: recorteCircular
                ? Padding(
                    padding: const EdgeInsets.all(_logoPadding),
                    child: Image.asset(
                      assetPath,
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                    ),
                  )
                : Image.asset(
                    assetPath,
                    width: size,
                    height: size,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
          ),
        ),
      ),
    );
  }
}
