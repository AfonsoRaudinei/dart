import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/design/sf_icons.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

/// Id da sanfona aberta na tela de Configurações (`null` = todas fechadas).
/// Só uma fica aberta por vez; o estado morre ao sair da tela.
final settingsOpenSectionProvider = StateProvider.autoDispose<String?>(
  (ref) => null,
);

/// Cartão recolhível das Configurações: título + resumo de uma linha quando
/// fechado; ao tocar, abre o conteúdo e fecha a sanfona que estava aberta.
class SettingsAccordionCard extends ConsumerWidget {
  const SettingsAccordionCard({
    super.key,
    required this.id,
    required this.title,
    required this.summary,
    required this.children,
  });

  final String id;
  final String title;
  final String summary;
  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOpen = ref.watch(settingsOpenSectionProvider) == id;
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelMedium ?? const TextStyle();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: context.premiumSurface,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Semantics(
              button: true,
              expanded: isOpen,
              label: title,
              excludeSemantics: true,
              child: InkWell(
                key: Key('settings_accordion_header_$id'),
                onTap: () {
                  HapticFeedback.lightImpact();
                  ref.read(settingsOpenSectionProvider.notifier).state = isOpen
                      ? null
                      : id;
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style:
                                  (theme.textTheme.bodyLarge ??
                                          const TextStyle())
                                      .copyWith(
                                        color: context.premiumTextPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                            ),
                            if (!isOpen && summary.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                summary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: labelStyle.copyWith(
                                  color: context.premiumTextSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      AnimatedRotation(
                        turns: isOpen ? 0.25 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          // icone-acao: indica abrir/fechar a seção
                          SFIcons.chevronRight,
                          color: context.premiumTextTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: isOpen
                  ? Column(
                      key: Key('settings_accordion_body_$id'),
                      children: [const Divider(height: 1), ...children],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
