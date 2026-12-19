import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';

import '../../../../ui/theme/premium/design_tokens.dart';
import 'novo_case_form_helpers.dart';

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
