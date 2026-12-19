import 'package:flutter/widgets.dart';
import 'package:soloforte_app/core/ui/sheets/widgets/sheet_action_button.dart';

/// Botão de publicar extraído do NovoCaseSheet.
class NovoCasePublicarButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onPressed;

  /// Sem metal escolhido o pin fica só no mapa do autor.
  final bool criarCasePrivado;

  const NovoCasePublicarButton({
    super.key,
    required this.isLoading,
    required this.onPressed,
    this.criarCasePrivado = false,
  });

  @override
  Widget build(BuildContext context) {
    return SheetActionButton(
      label: isLoading
          ? (criarCasePrivado ? 'Salvando...' : 'Publicando...')
          : (criarCasePrivado ? 'Deixar no meu mapa' : 'Publicar'),
      onPressed: isLoading ? null : onPressed,
    );
  }
}
