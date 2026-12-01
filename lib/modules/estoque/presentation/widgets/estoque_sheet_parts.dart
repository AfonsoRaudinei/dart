import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';

/// Peças das janelas do estoque. As cores vêm do tema da própria janela.

/// Respiro para o botão flutuante não cobrir Salvar, e para o teclado.
EdgeInsets estoqueSheetPadding(BuildContext context) {
  final teclado = MediaQuery.viewInsetsOf(context).bottom;
  // kFabSafeArea não inclui a faixa inferior do aparelho.
  final botao = kFabSafeArea + MediaQuery.viewPaddingOf(context).bottom + 8;
  return EdgeInsets.fromLTRB(16, 4, 16, math.max(botao, teclado + 24));
}

class EstoqueSheetTitulo extends StatelessWidget {
  const EstoqueSheetTitulo({super.key, required this.titulo, this.apoio});

  final String titulo;
  final String? apoio;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              color: visual.titleColor,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (apoio != null) ...[
            const SizedBox(height: 4),
            Text(
              apoio!,
              style: TextStyle(color: visual.subtitleColor, fontSize: 14),
            ),
          ],
        ],
      ),
    );
  }
}

/// Cartão com um grupo de campos.
class EstoqueSheetGrupo extends StatelessWidget {
  const EstoqueSheetGrupo({super.key, this.titulo, required this.children});

  final String? titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: visual.cardBackground,
        borderRadius: BorderRadius.circular(visual.cardRadius),
        border: Border.all(color: visual.cardBorder),
        boxShadow: visual.cardShadows,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (titulo != null) ...[
            Text(
              titulo!,
              style: TextStyle(
                color: visual.titleColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ...children,
        ],
      ),
    );
  }
}

InputDecoration estoqueCampoDecoracao(
  SoloForteSheetVisuals visual,
  String label,
) {
  OutlineInputBorder borda(Color cor) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(visual.inputRadius),
    borderSide: BorderSide(color: cor),
  );
  return InputDecoration(
    labelText: label,
    labelStyle: TextStyle(color: visual.subtitleColor),
    alignLabelWithHint: true,
    filled: true,
    fillColor: visual.inputFill,
    border: borda(visual.chipBorderInactive),
    enabledBorder: borda(visual.chipBorderInactive),
    focusedBorder: borda(visual.focusBorder),
  );
}

class EstoqueDataBotao extends StatelessWidget {
  const EstoqueDataBotao({
    super.key,
    required this.texto,
    required this.onPressed,
  });

  final String texto;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(
        Icons.calendar_today_outlined,
        size: 18,
        color: visual.iconStroke,
      ),
      label: Text(texto),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        foregroundColor: visual.titleColor,
        side: BorderSide(color: visual.chipBorderInactive),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(visual.inputRadius),
        ),
      ),
    );
  }
}

/// Aviso dentro da janela. Um SnackBar ficaria escondido atrás dela.
class EstoqueAviso extends StatelessWidget {
  const EstoqueAviso(this.mensagem, {super.key});

  final String mensagem;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.error_outline,
              size: 20,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                mensagem,
                style: TextStyle(color: visual.titleColor, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EstoqueBotaoPrincipal extends StatelessWidget {
  const EstoqueBotaoPrincipal({
    super.key,
    required this.texto,
    required this.onPressed,
  });

  final String texto;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        backgroundColor: visual.ctaBackground,
        foregroundColor: visual.ctaText,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(visual.ctaRadius),
        ),
      ),
      child: Text(texto),
    );
  }
}
