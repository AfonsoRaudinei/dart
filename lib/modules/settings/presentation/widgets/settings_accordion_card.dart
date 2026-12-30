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

/// Cartão recolhível das Configurações.
///
/// Cada seção tem a sua cor e um emblema que "sai" do cartão pelo canto
/// superior esquerdo: inclinado quando fechado, endireita e cresce quando
/// abre. A sombra ganha a cor da seção e aprofunda ao abrir. Ao tocar, abre o
/// conteúdo e fecha a sanfona que estava aberta.
class SettingsAccordionCard extends ConsumerWidget {
  const SettingsAccordionCard({
    super.key,
    required this.id,
    required this.title,
    required this.summary,
    required this.icon,
    required this.children,
    this.index = 0,
  });

  final String id;
  final String title;
  final String summary;
  final IconData icon;

  /// Posição na lista: escalona a entrada animada dos cartões.
  final int index;
  final List<Widget> children;

  static const double _badgeSize = 64;
  static const double _badgeOverflow = 18;
  static const Duration _anim = Duration(milliseconds: 320);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOpen = ref.watch(settingsOpenSectionProvider) == id;
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelMedium ?? const TextStyle();
    final dark = theme.brightness == Brightness.dark;
    final tone = dark ? Colors.white : Colors.black;

    final card = Padding(
      padding: const EdgeInsets.fromLTRB(16, _badgeOverflow + 6, 16, 6),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: _anim,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: context.premiumSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: tone.withValues(alpha: isOpen ? 0.16 : 0.0),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isOpen ? 0.16 : 0.07),
                  blurRadius: isOpen ? 30 : 16,
                  offset: Offset(0, isOpen ? 14 : 7),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: Material(
                color: Colors.transparent,
                child: Column(
                  children: [
                    Semantics(
                      button: true,
                      expanded: isOpen,
                      label: title,
                      excludeSemantics: true,
                      child: InkWell(
                        key: Key('settings_accordion_header_$id'),
                        splashColor: tone.withValues(alpha: 0.06),
                        highlightColor: tone.withValues(alpha: 0.03),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          ref.read(settingsOpenSectionProvider.notifier).state =
                              isOpen ? null : id;
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            _badgeSize + 30,
                            20,
                            14,
                            20,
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
                                                color:
                                                    context.premiumTextPrimary,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 17,
                                              ),
                                    ),
                                    AnimatedSize(
                                      duration: _anim,
                                      curve: Curves.easeOutCubic,
                                      alignment: Alignment.topLeft,
                                      child: (!isOpen && summary.isNotEmpty)
                                          ? Padding(
                                              padding: const EdgeInsets.only(
                                                top: 3,
                                              ),
                                              child: Text(
                                                summary,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: labelStyle.copyWith(
                                                  color: context
                                                      .premiumTextSecondary,
                                                ),
                                              ),
                                            )
                                          : const SizedBox(
                                              width: double.infinity,
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                              AnimatedContainer(
                                duration: _anim,
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: tone.withValues(
                                    alpha: isOpen ? 0.10 : 0.05,
                                  ),
                                ),
                                child: AnimatedRotation(
                                  turns: isOpen ? 0.25 : 0,
                                  duration: _anim,
                                  curve: Curves.easeOutBack,
                                  child: Icon(
                                    // icone-acao: indica abrir/fechar a seção
                                    SFIcons.chevronRight,
                                    size: 18,
                                    color: context.premiumTextSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: _anim,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: isOpen
                          ? TweenAnimationBuilder<double>(
                              key: Key('settings_accordion_body_$id'),
                              tween: Tween(begin: 0, end: 1),
                              duration: const Duration(milliseconds: 420),
                              curve: Curves.easeOut,
                              builder: (_, v, child) =>
                                  Opacity(opacity: v, child: child),
                              child: Column(
                                children: [
                                  Divider(
                                    height: 1,
                                    color: tone.withValues(alpha: 0.08),
                                  ),
                                  ...children,
                                ],
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Emblema que sai do cartão: botão redondo cinza em relevo, contorno
          // fino e glifo grafite (sem cor). Fechado = em relevo; aberto =
          // "apertado" (gradiente invertido, sem sombra).
          Positioned(
            left: 12,
            top: -_badgeOverflow,
            child: IgnorePointer(
              child: AnimatedScale(
                scale: isOpen ? 0.97 : 1.0,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: AnimatedContainer(
                  key: Key('settings_accordion_badge_$id'),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  width: _badgeSize,
                  height: _badgeSize,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: dark
                          ? (isOpen
                                ? const [Color(0xFF26282C), Color(0xFF34373C)]
                                : const [Color(0xFF3A3D42), Color(0xFF26282C)])
                          : (isOpen
                                ? const [Color(0xFFDADADA), Color(0xFFF4F4F4)]
                                : const [Color(0xFFF8F8F8), Color(0xFFDCDCDC)]),
                    ),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.55)
                          : const Color(0xFF1C1C1E),
                      width: 1.2,
                    ),
                    boxShadow: isOpen
                        ? const []
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: dark ? 0.5 : 0.22,
                              ),
                              blurRadius: 10,
                              offset: const Offset(0, 5),
                            ),
                            BoxShadow(
                              color: Colors.white.withValues(
                                alpha: dark ? 0.04 : 0.9,
                              ),
                              blurRadius: 3,
                              offset: const Offset(0, -1),
                            ),
                          ],
                  ),
                  child: Icon(
                    icon,
                    size: 28,
                    color: dark
                        ? const Color(0xFFE6E6E8)
                        : const Color(0xFF3A3A3C),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    // Entrada: sobe e aparece, escalonada pela posição na lista.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index * 80),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 26 * (1 - v)),
          child: child,
        ),
      ),
      child: card,
    );
  }
}
