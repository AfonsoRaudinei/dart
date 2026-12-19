import 'package:soloforte_app/core/ui/sheets/widgets/sheet_action_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/avaliacao_item.dart';
import 'avaliacao_card.dart';
import 'conclusao_bloco_widget.dart';
import 'novo_case_form_helpers.dart';

class NovoCaseAvaliacaoSection extends StatelessWidget {
  final List<AvaliacaoItem> avaliacoes;
  final String? avaliacaoAbertaId;
  final TextEditingController nomeTalhaoCtrl;
  final TextEditingController tamanhoHaCtrl;
  final bool hasConclusao;
  final TextEditingController conclusaoCtrl;
  final VoidCallback onAddAvaliacao;
  final ValueChanged<String> onToggleAvaliacao;
  final ValueChanged<AvaliacaoItem> onAvaliacaoChanged;
  final ValueChanged<String> onRemoveAvaliacao;
  final ValueChanged<String> onDuplicateAvaliacao;
  final VoidCallback onAddConclusao;
  final VoidCallback onRemoveConclusao;

  const NovoCaseAvaliacaoSection({
    super.key,
    required this.avaliacoes,
    required this.avaliacaoAbertaId,
    required this.nomeTalhaoCtrl,
    required this.tamanhoHaCtrl,
    required this.hasConclusao,
    required this.conclusaoCtrl,
    required this.onAddAvaliacao,
    required this.onToggleAvaliacao,
    required this.onAvaliacaoChanged,
    required this.onRemoveAvaliacao,
    required this.onDuplicateAvaliacao,
    required this.onAddConclusao,
    required this.onRemoveConclusao,
  });

  Widget _buildActionButton({
    required String label,
    required VoidCallback onTap,
  }) {
    return SheetActionButton(
      label: label,
      role: SheetActionRole.secondary,
      onPressed: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        novoCaseSectionLabel('Dados do Talhão'),
        const SizedBox(height: 8),
        novoCaseFieldBox(
          child: Column(
            children: [
              novoCaseTextInput(
                nomeTalhaoCtrl,
                'Nome do Talhão *',
                required: true,
              ),
              const NovoCaseFDivider(),
              novoCaseTextInput(
                tamanhoHaCtrl,
                'Tamanho (ha)',
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        novoCaseSectionLabel('Avaliações (${avaliacoes.length})'),
        const SizedBox(height: 10),
        ...List.generate(avaliacoes.length, (index) {
          final avaliacao = avaliacoes[index];
          return AvaliacaoCard(
            key: ValueKey(avaliacao.id),
            avaliacao: avaliacao,
            index: index,
            expanded: avaliacaoAbertaId == avaliacao.id,
            onToggleExpanded: () => onToggleAvaliacao(avaliacao.id),
            onChanged: onAvaliacaoChanged,
            onDelete: () => onRemoveAvaliacao(avaliacao.id),
            onDuplicate: () => onDuplicateAvaliacao(avaliacao.id),
          );
        }),
        _buildActionButton(
          label: 'Adicionar Avaliação',
          onTap: onAddAvaliacao,
        ),
        const SizedBox(height: 16),
        if (!hasConclusao)
          _buildActionButton(
            label: 'Adicionar Conclusão Técnica',
            onTap: onAddConclusao,
          )
        else
          ConclusaoBlocoWidget(
            conclusaoCtrl: conclusaoCtrl,
            onRemove: onRemoveConclusao,
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}
