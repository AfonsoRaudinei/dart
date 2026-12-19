import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';

import '../../../../ui/theme/premium/design_tokens.dart';
import 'foto_picker_widget.dart';
import 'novo_case_form_helpers.dart';

// As três ações da comparação têm formas diferentes de propósito: quem está no
// campo reconhece a forma antes de ler o texto.

/// Foto: quadro tracejado, a mesma linguagem das fotos vazias logo acima.
class AdicionarFotoQuadro extends StatelessWidget {
  const AdicionarFotoQuadro({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Semantics(
      button: true,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BordaTracejada(
          color: v.iconStroke.withValues(alpha: 0.55),
          radius: v.cardRadius,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(v.cardRadius),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Icon(
                    Icons.add_a_photo_outlined,
                    size: 26,
                    color: v.iconStroke,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Adicionar foto',
                    style: TextStyle(
                      color: v.ghostText,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Localização: linha com botão redondo, que fica verde depois de registrar.
class LocalizacaoAtualLinha extends StatelessWidget {
  const LocalizacaoAtualLinha({
    super.key,
    required this.buscando,
    required this.registrada,
    required this.erro,
    required this.onTap,
  });

  final bool buscando;
  final bool registrada;
  final String? erro;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final verde = v.isDark
        ? PremiumTokens.brandGreenDark
        : PremiumTokens.brandGreenAccessible;
    final cor = registrada ? verde : v.iconStroke;
    final situacao =
        erro ??
        (buscando
            ? 'Buscando posição...'
            : registrada
            ? 'Localização registrada.'
            : 'Marca onde esta comparação foi feita.');
    return Semantics(
      button: true,
      enabled: !buscando,
      child: Material(
        color: v.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(v.cardRadius),
          side: BorderSide(color: v.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: buscando ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Usar localização atual',
                        style: TextStyle(
                          color: v.titleColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        situacao,
                        style: TextStyle(
                          color: registrada && erro == null && !buscando
                              ? verde
                              : v.subtitleColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cor.withValues(alpha: 0.14),
                  ),
                  child: buscando
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: cor,
                          ),
                        )
                      : Icon(
                          registrada
                              ? Icons.check_rounded
                              : Icons.my_location_rounded,
                          color: cor,
                          size: 22,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Parâmetros: seção própria (são números, não mídia) com botão em pílula.
class ParametrosCabecalho extends StatelessWidget {
  const ParametrosCabecalho({super.key});

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        novoCaseSectionLabel('Parâmetros'),
        const SizedBox(height: 4),
        Text(
          'Compare números: testemunha e teste.',
          style: TextStyle(fontSize: 12, color: v.subtitleColor),
        ),
      ],
    );
  }
}

class AdicionarParametroPilula extends StatelessWidget {
  const AdicionarParametroPilula({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.bar_chart_rounded, size: 20),
        label: const Text('Adicionar Parâmetro'),
        style: FilledButton.styleFrom(
          backgroundColor: v.ghostText.withValues(alpha: 0.14),
          foregroundColor: v.ghostText,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
