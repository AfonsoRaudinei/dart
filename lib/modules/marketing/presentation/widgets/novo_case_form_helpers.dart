import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

/// Valor persistido em [MarketingCase.produtorFazenda]: texto manual ou fallback do cliente.
String marketingEffectiveProdutorFazenda({
  required String manualProdutor,
  required String? selectedClientName,
}) {
  final manual = manualProdutor.trim();
  if (manual.isNotEmpty) return manual;
  final clientName = selectedClientName?.trim() ?? '';
  return clientName;
}

/// Campo Produtor/Fazenda obrigatório somente sem cliente no dropdown.
bool marketingProdutorFieldRequired({required String? clientId}) {
  return clientId == null;
}

/// Pré-preenchimento da visita: evita duplicar só o nome do cliente no campo.
String marketingVisitInitialProdutorFieldText({
  required String? producerFarmLabel,
  required String? clientName,
}) {
  final label = producerFarmLabel?.trim() ?? '';
  if (label.isEmpty) return '';
  final client = clientName?.trim() ?? '';
  if (client.isNotEmpty && label == client) return '';
  return label;
}

/// Helpers compartilhados pelas seções do NovoCaseSheet.
/// Funções top-level e widget auxiliar — sem estado, sem providers.

Color novoCasePrimaryTextColor(BuildContext context) {
  final v = SoloForteSheetVisuals.of(context);
  return soloForteSheetIsIos(context) ? v.titleColor : v.inputText;
}

Color novoCaseSecondaryTextColor(BuildContext context) {
  final v = SoloForteSheetVisuals.of(context);
  return soloForteSheetIsIos(context) ? v.subtitleColor : v.inputHint;
}

Color novoCaseAccentColor(BuildContext context) {
  final v = SoloForteSheetVisuals.of(context);
  return soloForteSheetIsIos(context) ? v.iconStroke : context.themeAccent;
}

BoxDecoration novoCaseInnerCardDecoration(
  BuildContext context, {
  bool selected = false,
}) {
  final v = SoloForteSheetVisuals.of(context);
  if (soloForteSheetIsIos(context)) {
    return BoxDecoration(
      color: v.cardBackground,
      borderRadius: BorderRadius.circular(v.cardRadius),
      border: Border.all(color: selected ? v.iconStroke : v.cardBorder),
      boxShadow: selected
          ? const [
              BoxShadow(
                color: Color.fromRGBO(0, 0, 0, 0.08),
                offset: Offset(0, 10),
                blurRadius: 28,
              ),
            ]
          : null,
    );
  }
  return BoxDecoration(
    color: v.inputFill,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(
      color: selected ? context.themeAccent : PremiumTokens.hairlineLight,
    ),
    boxShadow: selected
        ? const [
            BoxShadow(
              color: Color.fromRGBO(0, 0, 0, 0.08),
              offset: Offset(0, 10),
              blurRadius: 28,
            ),
          ]
        : null,
  );
}

ButtonStyle novoCaseGhostOutlinedButtonStyle(BuildContext context) {
  final v = SoloForteSheetVisuals.of(context);
  // Botão "tonal" estilo iOS: fundo suave, hairline discreta, baixo e leve.
  return OutlinedButton.styleFrom(
    foregroundColor: v.ghostText,
    backgroundColor: v.ghostText.withValues(alpha: 0.07),
    side: BorderSide(color: v.ghostBorder.withValues(alpha: 0.45), width: 0.8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    minimumSize: const Size.fromHeight(36),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    iconSize: 18,
    textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
  );
}

Widget novoCaseSectionLabel(String label) {
  return Builder(
    builder: (context) {
      final v = SoloForteSheetVisuals.of(context);
      return Text(
        label.toUpperCase(),
        style: TextStyle(
          color: v.titleColor,
          fontWeight: v.sectionWeight,
          fontSize: v.sectionFontSize,
        ),
      );
    },
  );
}

Widget novoCaseFieldBox({required Widget child}) {
  return Builder(
    builder: (context) {
      final v = SoloForteSheetVisuals.of(context);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: v.cardBackground,
          borderRadius: BorderRadius.circular(v.cardRadius),
          border: Border.all(color: v.cardBorder),
        ),
        child: child,
      );
    },
  );
}

Widget novoCaseTextInput(
  TextEditingController controller,
  String hint, {
  TextInputType keyboardType = TextInputType.text,
  bool required = false,
  int maxLines = 1,
  void Function(String)? onChanged,
  bool rotuloFixo = false,
  EdgeInsets scrollPadding = const EdgeInsets.all(20),
}) {
  return Builder(
    builder: (context) {
      final v = SoloForteSheetVisuals.of(context);
      final textColor = v.titleColor;
      final hintColor = v.subtitleColor;
      // Um único card: o chrome vem de [novoCaseFieldBox]. Sem fill/borda
      // do InputDecorationTheme (OutlineInputBorder) — evita quadro-no-card.
      final fill = v.isIos ? Colors.transparent : v.cardBackground;

      return TextFormField(
        controller: controller,
        // O teclado numérico do iOS não tem vírgula sem `decimal: true`.
        keyboardType: keyboardType == TextInputType.number
            ? const TextInputType.numberWithOptions(decimal: true)
            : keyboardType,
        maxLines: maxLines,
        onChanged: onChanged,
        scrollPadding: scrollPadding,
        style: TextStyle(color: textColor, fontSize: 14),
        decoration: InputDecoration(
          // Com valor já preenchido (edição) o hint some; o rótulo fica.
          labelText: rotuloFixo ? hint : null,
          labelStyle: TextStyle(color: hintColor, fontSize: 14),
          hintText: rotuloFixo ? null : hint,
          hintStyle: TextStyle(color: hintColor, fontSize: 14),
          filled: true,
          fillColor: fill,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          isDense: true,
        ),
        validator: required
            ? (v) =>
                  (v == null || v.trim().isEmpty) ? 'Campo obrigatório' : null
            : null,
      );
    },
  );
}

/// Linha de formulário com ícone e rótulo que sobe ao preencher: o nome do
/// campo continua na tela. O exemplo só aparece com o campo em foco.
Widget novoCaseCampoLinha({
  required IconData icon,
  required TextEditingController controller,
  required String label,
  String? exemplo,
  bool required = false,
  FocusNode? focusNode,
  Key? fieldKey,
  TextInputType keyboardType = TextInputType.text,
  TextCapitalization textCapitalization = TextCapitalization.sentences,
  EdgeInsets scrollPadding = const EdgeInsets.all(20),
}) {
  return Builder(
    builder: (context) {
      final v = SoloForteSheetVisuals.of(context);
      return Row(
        children: [
          Icon(icon, size: 20, color: v.iconStroke),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              key: fieldKey,
              controller: controller,
              focusNode: focusNode,
              // O teclado numérico do iOS não tem vírgula sem `decimal: true`.
              keyboardType: keyboardType == TextInputType.number
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : keyboardType,
              textCapitalization: textCapitalization,
              scrollPadding: scrollPadding,
              autocorrect: false,
              style: TextStyle(color: v.titleColor, fontSize: 15),
              decoration: InputDecoration(
                labelText: label,
                labelStyle: TextStyle(color: v.subtitleColor, fontSize: 14),
                floatingLabelStyle: TextStyle(
                  color: v.subtitleColor,
                  fontSize: 14,
                ),
                hintText: exemplo,
                hintStyle: TextStyle(
                  color: v.subtitleColor.withValues(alpha: 0.6),
                  fontSize: 14,
                ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                isDense: true,
              ),
              validator: required
                  ? (valor) => (valor == null || valor.trim().isEmpty)
                        ? 'Campo obrigatório'
                        : null
                  : null,
            ),
          ),
        ],
      );
    },
  );
}

/// Sugestões de um toque, em linha que rola. São atalhos: o campo segue livre.
class NovoCaseSugestoes extends StatelessWidget {
  const NovoCaseSugestoes({
    super.key,
    required this.opcoes,
    required this.onTap,
    this.selecionada,
  });

  final List<String> opcoes;
  final String? selecionada;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final opcao in opcoes)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: OutlinedButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onTap(opcao);
                },
                style: novoCaseGhostOutlinedButtonStyle(context).copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
                  backgroundColor: opcao == selecionada
                      ? WidgetStatePropertyAll(v.ctaBackground)
                      : null,
                  foregroundColor: opcao == selecionada
                      ? WidgetStatePropertyAll(v.ctaText)
                      : null,
                ),
                child: Text(opcao),
              ),
            ),
        ],
      ),
    );
  }
}

/// Vendedor opcional — mesmo bloco no criar e no editar (avaliação / antes-depois).
List<Widget> novoCaseVendedorOptionalFields({
  required TextEditingController nomeVendedorCtrl,
  required TextEditingController telefoneCtrl,
}) {
  return [
    const SizedBox(height: 20),
    novoCaseSectionLabel('Vendedor (opcional)'),
    const SizedBox(height: 8),
    novoCaseFieldBox(
      child: Column(
        children: [
          novoCaseTextInput(nomeVendedorCtrl, 'Nome do Vendedor'),
          const NovoCaseFDivider(),
          novoCaseTextInput(
            telefoneCtrl,
            'Telefone',
            keyboardType: TextInputType.phone,
          ),
        ],
      ),
    ),
  ];
}

/// Divisor interno entre campos de um fieldBox.
class NovoCaseFDivider extends StatelessWidget {
  const NovoCaseFDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Divider(height: 0.5, thickness: 0.5, color: v.dividerColor);
  }
}
