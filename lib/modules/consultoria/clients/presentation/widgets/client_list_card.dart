import 'package:flutter/material.dart';

import '../../../../../core/design/sf_icons.dart';
import '../../../../../ui/components/premium/premium_card.dart';
import '../../../../../ui/components/premium/premium_motion.dart';
import '../../../../../ui/theme/premium/design_tokens.dart';
import 'client_avatar_widget.dart';

/// Cartão da lista Clientes. O mesmo desenho vale para o cliente próprio e
/// para o compartilhado, que só ganha a etiqueta.
class ClientListCard extends StatelessWidget {
  const ClientListCard({
    super.key,
    required this.name,
    this.photoPath,
    this.details = const [],
    this.badge,
    required this.onTap,
  });

  final String name;
  final String? photoPath;

  /// Cidade, telefone e o que mais couber numa linha. Vazios são ignorados.
  final List<String> details;
  final Widget? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final line = [
      for (final item in details)
        if (item.trim().isNotEmpty) item.trim(),
    ].join(' · ');

    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: PressableScale(
          child: PremiumCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                ClientAvatarWidget(fotoPath: photoPath, nome: name, radius: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: context.premiumTextPrimary,
                        ),
                      ),
                      if (line.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          line,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.premiumTextSecondary,
                          ),
                        ),
                      ],
                      if (badge != null) ...[const SizedBox(height: 6), badge!],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(SFIcons.chevronRight, color: context.premiumTextTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
