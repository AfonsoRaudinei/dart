import 'package:flutter/material.dart';

import 'novo_case_form_helpers.dart';

/// Seção "Campo de teste" do Editar case: o resumo do teste já vinculado ou,
/// sem teste, o botão que leva ao mapa para desenhá-lo.
class EditCaseCampoTesteSection extends StatelessWidget {
  const EditCaseCampoTesteSection({
    super.key,
    required this.vinculado,
    required this.resumo,
    required this.titleColor,
    this.onDesenhar,
  });

  final bool vinculado;
  final String resumo;
  final Color titleColor;
  final VoidCallback? onDesenhar;

  @override
  Widget build(BuildContext context) {
    if (!vinculado && onDesenhar == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          novoCaseSectionLabel('Campo de teste'),
          const SizedBox(height: 8),
          if (vinculado)
            Text(
              resumo,
              key: const Key('edit_case_campo_teste_resumo'),
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: titleColor),
            )
          else
            TextButton(
              key: const Key('edit_case_desenhar_campo_teste_btn'),
              onPressed: onDesenhar,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              child: const Text('Desenhar campo de teste'),
            ),
        ],
      ),
    );
  }
}
