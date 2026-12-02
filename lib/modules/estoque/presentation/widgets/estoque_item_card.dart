import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/theme/premium/design_tokens.dart';
import '../../data/estoque_repository.dart';
import '../../domain/estoque_datas.dart';
import '../../domain/estoque_direcao.dart';
import '../../domain/estoque_saldo.dart';
import '../providers/estoque_providers.dart';
import 'estoque_item_sheet.dart';
import 'estoque_movimento_sheet.dart';

/// Um insumo dentro da categoria: saldo em destaque, validade e as quatro ações.
class EstoqueItemCard extends ConsumerWidget {
  const EstoqueItemCard({super.key, required this.linha});

  final EstoqueItemComSaldo linha;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = linha.item;
    final validade = item.validade;
    final vencido = estoqueEstaVencido(validade);
    final acabou = linha.saldo.abs() < EstoqueSaldo.epsilon;
    final indicacao = item.indicacao ?? '';

    void lancar(EstoqueDirecao direcao) =>
        showEstoqueMovimentoSheet(context, ref, item: item, direcao: direcao);

    final dose = (item.dose ?? '').trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.nome,
                    style: TextStyle(
                      color: context.premiumTextPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (dose.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      dose,
                      style: TextStyle(
                        color: context.premiumTextSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  estoqueRotuloSaldo(linha.saldo, item.unidade),
                  style: TextStyle(
                    color: context.premiumTextPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  acabou ? 'acabou' : 'em estoque',
                  style: TextStyle(
                    color: context.premiumTextSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
        if (validade != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _Validade(data: validade, vencido: vencido),
          ),
        ],
        if (indicacao.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            indicacao,
            style: TextStyle(
              color: context.premiumTextSecondary,
              fontSize: 14,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 6),
        Row(
          children: [
            _Acao(
              icon: Icons.add_circle_outline,
              texto: 'Entrada',
              onTap: () => lancar(EstoqueDirecao.entrada),
            ),
            _Acao(
              icon: Icons.remove_circle_outline,
              texto: 'Saída',
              onTap: () => lancar(EstoqueDirecao.saida),
            ),
            _Acao(
              icon: Icons.edit_outlined,
              texto: 'Editar',
              onTap: () => showEstoqueItemSheet(context, ref, item: item),
            ),
            _Acao(
              icon: Icons.delete_outline,
              texto: 'Remover',
              cor: Theme.of(context).colorScheme.error,
              onTap: () => _excluir(context, ref),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _excluir(BuildContext context, WidgetRef ref) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remover insumo'),
        content: Text('Remover ${linha.item.nome} do estoque?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await ref.read(estoqueRepositoryProvider).excluirItem(linha.item.id);
      await ref.read(estoqueListaProvider.notifier).recarregar();
    } on EstoqueRegraException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

/// Fundo claro com texto escuro: legível no tema claro e no escuro.
class _Validade extends StatelessWidget {
  const _Validade({required this.data, required this.vencido});

  final DateTime data;
  final bool vencido;

  @override
  Widget build(BuildContext context) {
    const texto = Color(0xFF1F2937);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: vencido ? const Color(0xFFFEE2E2) : const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            vencido ? Icons.warning_amber_rounded : Icons.event_outlined,
            size: 16,
            color: vencido ? const Color(0xFFB91C1C) : texto,
          ),
          const SizedBox(width: 6),
          Text(
            vencido
                ? 'Vencido em ${estoqueDataExibicao(data)}'
                : 'Validade ${estoqueDataExibicao(data)}',
            style: const TextStyle(
              color: texto,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ação com ícone e nome, para ninguém precisar adivinhar.
class _Acao extends StatelessWidget {
  const _Acao({
    required this.icon,
    required this.texto,
    required this.onTap,
    this.cor,
  });

  final IconData icon;
  final String texto;
  final VoidCallback onTap;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final destaque = cor ?? context.themeAccent;
    return Expanded(
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                Icon(icon, size: 22, color: destaque),
                const SizedBox(height: 4),
                Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.premiumTextPrimary,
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
