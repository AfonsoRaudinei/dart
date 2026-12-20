import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:soloforte_app/core/widgets/map/floating_map_pin.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import 'package:flutter_map/flutter_map.dart';
import '../../../core/domain/publicacao.dart';

/// Gerador de pins para publicações no mapa público.
///
/// Exibe publicações como markers clusterizados.
/// **SOMENTE VISUALIZAÇÃO** - sem ações de edição/exclusão.
class PublicPublicationPins {
  /// Cria lista de markers para publicações públicas com animação fade in
  static List<Marker> createMarkers(
    List<Publicacao> publications,
    Function(Publicacao) onTap,
  ) {
    return publications.map((pub) {
      return Marker(
        key: ValueKey('pub_${pub.id}'),
        point: pub.location,
        width: _PublicationPin.size,
        height: FloatingMapPin.heightFor(_PublicationPin.size),
        alignment: FloatingMapPin.alignmentFor(
          FloatingMapPin.heightFor(_PublicationPin.size),
        ),
        rotate: true,
        child: TweenAnimationBuilder<double>(
          duration: const Duration(milliseconds: 400),
          tween: Tween(begin: 0.0, end: 1.0),
          curve: Curves.easeOut,
          builder: (context, value, child) {
            return Opacity(
              opacity: value,
              child: Transform.scale(scale: value, child: child),
            );
          },
          child: GestureDetector(
            onTap: () => onTap(pub),
            child: FloatingMapPin(
              bodyHeight: _PublicationPin.size,
              seed: pub.location,
              child: _PublicationPin(publication: pub),
            ),
          ),
        ),
      );
    }).toList();
  }
}

/// Widget individual do pin de publicação
class _PublicationPin extends StatelessWidget {
  final Publicacao publication;

  const _PublicationPin({required this.publication});

  static const double size = 50;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Pin principal
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: _getTypeColor(publication.type),
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                offset: const Offset(0, 2),
                blurRadius: 8,
              ),
            ],
          ),
          child: ClipOval(
            child: publication.media.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: publication.coverMedia.path,
                    fit: BoxFit.cover,
                    memCacheWidth: 100,
                    memCacheHeight: 100,
                    errorWidget: (context, url, error) {
                      return _buildPlaceholder(context);
                    },
                    placeholder: (context, url) {
                      return _buildPlaceholder(context);
                    },
                  )
                : _buildPlaceholder(context),
          ),
        ),

        // Badge de tipo (opcional)
        Positioned(
          top: -2,
          right: -2,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: _getTypeColor(publication.type),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Icon(
              _getTypeIcon(publication.type),
              size: 10,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    return Container(
      color: context.premiumSurface,
      child: Icon(Icons.image, color: context.premiumTextSecondary, size: 24),
    );
  }

  Color _getTypeColor(PublicacaoType type) {
    switch (type) {
      case PublicacaoType.institucional:
        return PremiumTokens.brandGreen;
      case PublicacaoType.tecnico:
        return const Color(0xFF9C27B0); // Roxo
      case PublicacaoType.resultado:
        return PremiumTokens.brandGreen;
      case PublicacaoType.comparativo:
        return const Color(0xFFFF9800); // Laranja
      case PublicacaoType.caseSucesso:
        return const Color(0xFF2196F3); // Azul
    }
  }

  IconData _getTypeIcon(PublicacaoType type) {
    switch (type) {
      case PublicacaoType.institucional:
        return Icons.business;
      case PublicacaoType.tecnico:
        return Icons.science;
      case PublicacaoType.resultado:
        return Icons.trending_up;
      case PublicacaoType.comparativo:
        return Icons.compare;
      case PublicacaoType.caseSucesso:
        return Icons.star;
    }
  }
}
