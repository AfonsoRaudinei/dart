import 'package:flutter/material.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/domain/soy_phenology.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

const String _estadiosAssetDir = 'assets/ESTADIOS';

/// Caminhos reais dos arquivos (alguns nomes têm espaço antes de `.png`).
const Map<String, String> _estadioImageAssets = {
  'VE': '$_estadiosAssetDir/VE.png',
  'VC': '$_estadiosAssetDir/VC.png',
  'V1': '$_estadiosAssetDir/V1.png',
  'V2': '$_estadiosAssetDir/V2.png',
  'V3': '$_estadiosAssetDir/V3.png',
  'V4': '$_estadiosAssetDir/V4.png',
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

class ProducerCalendarEstadios extends StatelessWidget {
  const ProducerCalendarEstadios({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView.separated(
      key: const Key('producer-calendar-estadios'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, kFabSafeArea),
      itemCount: kEstadios.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Text(
            'O que observar em cada fase da soja.',
            style: theme.textTheme.bodyMedium,
          );
        }
        final estadio = kEstadios[index - 1];
        return Card(
          child: Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              leading: _EstadioListThumb(estadio: estadio),
              title: Text(estadioDisplayTitle(estadio)),
              subtitle: Text(estadio.description),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                if (_estadioImageAssets.containsKey(estadio.code))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Center(
                      child: _EstadioArtwork(
                        estadio: estadio,
                        size: 200,
                        cacheWidth: 400,
                      ),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'A partir de ${estadio.dap} dias após a emergência',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 8),
                for (final note in estadio.attention)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(note),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EstadioListThumb extends StatelessWidget {
  const _EstadioListThumb({required this.estadio});

  final EstadioData estadio;

  static const double _size = 72;

  @override
  Widget build(BuildContext context) {
    final asset = estadioImageAssetPath(estadio.code);
    if (asset != null) {
      return _EstadioArtwork(
        estadio: estadio,
        size: _size,
        cacheWidth: 144,
      );
    }
    return _EstadioCodeBadge(code: estadio.code);
  }
}

class _EstadioCodeBadge extends StatelessWidget {
  const _EstadioCodeBadge({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    return SizedBox(
      key: Key('estadio-badge-$code'),
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: PremiumTokens.brandGreen.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            code,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: PremiumTokens.brandGreenAccessible,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ),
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
      child: ClipOval(
        child: Transform.scale(
          scale: 1.08,
          child: Image.asset(
            asset,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            cacheHeight: cacheWidth,
            errorBuilder: (_, _, _) => _EstadioCodeBadge(code: estadio.code),
          ),
        ),
      ),
    );
  }
}