import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';

import '../../../../ui/theme/premium/design_tokens.dart';

// Cada ação da comparação se reconhece pelo ícone e pela cor antes do texto.

/// Ícone redondo com o nome na frente: a forma das ações de foto e localização.
class _AcaoRedonda extends StatelessWidget {
  const _AcaoRedonda({
    required this.icone,
    required this.nome,
    required this.cor,
    required this.onTap,
    this.ocupado = false,
  });

  final IconData icone;
  final String nome;
  final Color cor;
  final VoidCallback? onTap;
  final bool ocupado;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: onTap,
        icon: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cor.withValues(alpha: 0.12),
          ),
          child: ocupado
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: CircularProgressIndicator(strokeWidth: 2, color: cor),
                )
              : Icon(icone, color: cor, size: 24),
        ),
        label: Text(nome),
        style: TextButton.styleFrom(
          foregroundColor: v.titleColor,
          disabledForegroundColor: v.subtitleColor,
          padding: const EdgeInsets.only(right: 12),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Foto: câmera na cor do app.
class NovaFotoBotao extends StatelessWidget {
  const NovaFotoBotao({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _AcaoRedonda(
      icone: Icons.photo_camera_outlined,
      nome: 'Nova foto',
      cor: SoloForteSheetVisuals.of(context).iconStroke,
      onTap: onTap,
    );
  }
}

/// Localização: vermelho para destacar; vira check verde depois de registrar.
class LocalizacaoAtualBotao extends StatelessWidget {
  const LocalizacaoAtualBotao({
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AcaoRedonda(
          icone: registrada ? Icons.check_rounded : Icons.my_location_rounded,
          nome: buscando
              ? 'Buscando posição...'
              : registrada
              ? 'Localização registrada'
              : 'Localização',
          cor: registrada ? verde : PremiumTokens.alertError,
          ocupado: buscando,
          onTap: buscando ? null : onTap,
        ),
        if (erro != null)
          Text(erro!, style: TextStyle(fontSize: 12, color: v.subtitleColor)),
      ],
    );
  }
}

/// Parâmetro: gráfico de barras, são números que se comparam.
/// Botão cheio (cor do CTA do tema) para não se perder entre os cards.
class NovoParametroBotao extends StatelessWidget {
  const NovoParametroBotao({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return FilledButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.bar_chart_rounded, size: 20),
      label: const Text('Adicionar parâmetro'),
      style: FilledButton.styleFrom(
        backgroundColor: v.ctaBackground,
        foregroundColor: v.ctaText,
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(v.ctaRadius),
        ),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Escolha do gráfico da comparação: todos os parâmetros juntos ou um por
/// parâmetro, cada um na sua escala.
class GraficoModoSeletor extends StatelessWidget {
  const GraficoModoSeletor({
    super.key,
    required this.individual,
    required this.onChanged,
  });

  final bool individual;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    Widget opcao(String nome, bool valor) {
      final ativo = individual == valor;
      return Expanded(
        child: OutlinedButton(
          onPressed: () => onChanged(valor),
          style: OutlinedButton.styleFrom(
            foregroundColor: ativo ? v.ctaText : v.titleColor,
            backgroundColor: ativo ? v.ctaBackground : Colors.transparent,
            side: BorderSide(
              color: ativo ? v.ctaBackground : v.chipBorderInactive,
            ),
            minimumSize: const Size.fromHeight(40),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(v.chipRadius),
            ),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Text(nome),
        ),
      );
    }

    return Row(
      children: [
        opcao('Completo', false),
        const SizedBox(width: 8),
        opcao('Individual', true),
      ],
    );
  }
}
