import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../ui/components/premium/premium_page_title.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../data/estoque_repository.dart';
import '../../domain/estoque_datas.dart';
import '../../domain/estoque_direcao.dart';
import '../providers/estoque_providers.dart';
import '../widgets/estoque_item_sheet.dart';
import '../widgets/estoque_movimento_sheet.dart';

class EstoqueScreen extends ConsumerWidget {
  const EstoqueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(estoqueListaProvider);
    return Scaffold(
      backgroundColor: context.premiumBackground,
      body: SafeArea(
        child: lista.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _Estado(
            mensagem: error is EstoqueRegraException
                ? error.message
                : 'Não foi possível carregar o estoque.',
            acao: 'Tentar de novo',
            onPressed: () => ref.invalidate(estoqueListaProvider),
          ),
          data: (itens) => ListView(
            padding: const EdgeInsets.only(bottom: kFabSafeArea),
            children: [
              const PremiumPageTitle('Estoque'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text(
                  'Entrada e saída de insumos',
                  style: TextStyle(color: context.premiumTextSecondary),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FilledButton.icon(
                  onPressed: () => showEstoqueItemSheet(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Novo insumo'),
                ),
              ),
              const SizedBox(height: 12),
              if (itens.isEmpty)
                const _Estado(mensagem: 'Nenhum insumo no estoque.')
              else
                for (final linha in itens) _ItemCard(linha: linha),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends ConsumerWidget {
  const _ItemCard({required this.linha});

  final EstoqueItemComSaldo linha;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = linha.item;
    final validade = item.validade;
    final hoje = DateTime.now();
    final inicioHoje = DateTime(hoje.year, hoje.month, hoje.day);
    final vencido =
        validade != null &&
        DateTime(
          validade.year,
          validade.month,
          validade.day,
        ).isBefore(inicioHoje);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      color: context.premiumSurface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.nome,
                    style: TextStyle(
                      color: context.premiumTextPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  estoqueRotuloSaldo(linha.saldo, item.unidade),
                  style: TextStyle(
                    color: context.premiumTextPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${item.tipo} · ${item.unidade}',
              style: TextStyle(color: context.premiumTextSecondary),
            ),
            if (validade != null)
              Text(
                vencido
                    ? 'Vencido em ${estoqueDataExibicao(validade)}'
                    : 'Validade ${estoqueDataExibicao(validade)}',
                style: TextStyle(
                  color: vencido
                      ? Theme.of(context).colorScheme.error
                      : context.premiumTextSecondary,
                ),
              ),
            if ((item.indicacao ?? '').isNotEmpty)
              Text(
                item.indicacao!,
                style: TextStyle(color: context.premiumTextSecondary),
              ),
            Row(
              children: [
                TextButton(
                  onPressed: () => showEstoqueMovimentoSheet(
                    context,
                    ref,
                    item: item,
                    direcao: EstoqueDirecao.entrada,
                  ),
                  child: const Text('Entrada'),
                ),
                TextButton(
                  onPressed: () => showEstoqueMovimentoSheet(
                    context,
                    ref,
                    item: item,
                    direcao: EstoqueDirecao.saida,
                  ),
                  child: const Text('Saída'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Editar',
                  onPressed: () =>
                      showEstoqueItemSheet(context, ref, item: item),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Remover',
                  onPressed: () => _excluir(context, ref),
                  icon: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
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

class _Estado extends StatelessWidget {
  const _Estado({required this.mensagem, this.acao, this.onPressed});

  final String mensagem;
  final String? acao;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(mensagem, style: TextStyle(color: context.premiumTextSecondary)),
          if (acao != null && onPressed != null) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: onPressed, child: Text(acao!)),
          ],
        ],
      ),
    );
  }
}
