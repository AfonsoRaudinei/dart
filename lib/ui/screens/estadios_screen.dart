import 'package:flutter/material.dart';

import '../../core/constants/layout_constants.dart';
import '../../core/domain/soy_phenology.dart';
import '../theme/premium/design_tokens.dart';
import '../components/premium/premium_card.dart';
import '../components/premium/premium_page_title.dart';

const String _estadiosAssetDir = 'assets/ESTADIOS';

/// Caminhos reais dos arquivos (alguns nomes têm espaço antes de `.png`).
const Map<String, String> _estadioImageAssets = {
  'VE': '$_estadiosAssetDir/VE.png',
  'VC': '$_estadiosAssetDir/VC.png',
  'V1': '$_estadiosAssetDir/V1.png',
  'V2': '$_estadiosAssetDir/V2.png',
  'V3': '$_estadiosAssetDir/V3.png',
  'V4': '$_estadiosAssetDir/V4.png',
  'V5': '$_estadiosAssetDir/V5.png',
  'R1': '$_estadiosAssetDir/R1 .png',
  'R2': '$_estadiosAssetDir/R2.png',
  'R3': '$_estadiosAssetDir/R3.png',
  'R4': '$_estadiosAssetDir/R4 .png',
  'R5.1': '$_estadiosAssetDir/R5.png',
  'R5.3': '$_estadiosAssetDir/R5.png',
  'R5.5': '$_estadiosAssetDir/R5.png',
  'R6': '$_estadiosAssetDir/R6.png',
  'R7': '$_estadiosAssetDir/R7.png',
  'R8': '$_estadiosAssetDir/R8.png',
};

String? estadioImageAssetPath(String code) => _estadioImageAssets[code];

/// Título sem o prefixo `CODE - `.
String estadioDisplayTitle(EstadioData estadio) {
  final separator = ' - ';
  final idx = estadio.name.indexOf(separator);
  if (idx >= 0) {
    return estadio.name.substring(idx + separator.length);
  }
  return estadio.name;
}

class EstadiosScreen extends StatelessWidget {
  const EstadiosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.premiumBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const PremiumPageTitle('Estádios'),
            Expanded(
              child: ListView.separated(
                key: const Key('estadios-list'),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, kFabSafeArea),
                itemCount: kEstadios.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Text(
                      'O que observar em cada fase da soja.',
                      style: TextStyle(
                        fontSize: 14,
                        color: context.premiumTextSecondary,
                      ),
                    );
                  }
                  return _EstadioCard(estadio: kEstadios[index - 1]);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mesmo cartão da aba Plantios: a sigla no quadro e o nome da fase em
/// destaque.
class _EstadioCard extends StatelessWidget {
  const _EstadioCard({required this.estadio});

  final EstadioData estadio;

  @override
  Widget build(BuildContext context) {
    final accent = context.themeAccent;
    final name = estadioDisplayTitle(estadio);
    final hasArt = estadioImageAssetPath(estadio.code) != null;
    const noBorder = Border();

    return DecoratedBox(
      decoration: premiumCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          // Mantém o cartão aberto depois de rolar a lista.
          key: PageStorageKey<String>('producer-estadio-${estadio.code}'),
          shape: noBorder,
          collapsedShape: noBorder,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          iconColor: context.premiumTextTertiary,
          collapsedIconColor: context.premiumTextTertiary,
          leading: hasArt
              ? _EstadioArtwork(estadio: estadio, size: 72, cacheWidth: 144)
              : _EstadioCodeBadge(code: estadio.code),
          title: Text(
            name,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.premiumTextPrimary,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              estadio.description,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: context.premiumTextSecondary,
              ),
            ),
          ),
          children: [
            _hairline(context),
            if (hasArt)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Center(
                  child: _EstadioArtwork(
                    estadio: estadio,
                    size: 200,
                    cacheWidth: 400,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                // Com a ilustração, a sigla some da lista; ela volta aqui.
                estadio.dap == 0
                    ? '${estadio.code} · Começa na emergência'
                    : '${estadio.code} · A partir de ${estadio.dap} dias '
                          'após a emergência',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ),
            for (final note in estadio.attention)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7, right: 10),
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        note,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: context.premiumTextPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _hairline(BuildContext context) => Container(
    height: PremiumTokens.hairlineThickness,
    color: context.premiumHairline,
  );
}

/// Fases sem ilustração mostram a sigla no mesmo espaço.
class _EstadioCodeBadge extends StatelessWidget {
  const _EstadioCodeBadge({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return PremiumIconSquare(
      key: Key('estadio-badge-$code'),
      text: code,
      size: 72,
    );
  }
}

class _EstadioArtwork extends StatelessWidget {
  const _EstadioArtwork({
    required this.estadio,
    required this.size,
    required this.cacheWidth,
  });

  final EstadioData estadio;
  final double size;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final asset = estadioImageAssetPath(estadio.code);
    if (asset == null) {
      return _EstadioCodeBadge(code: estadio.code);
    }
    return SizedBox(
      key: Key('estadio-thumb-${estadio.code}'),
      width: size,
      height: size,
      // As ilustrações são quadradas e o aro ocupa a imagem inteira: o
      // recorte redondo tira só os cantos, sem ampliar.
      child: ClipOval(
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.contain,
          cacheWidth: cacheWidth,
          errorBuilder: (_, _, _) => _EstadioCodeBadge(code: estadio.code),
        ),
      ),
    );
  }
}
