import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../ui/components/premium/premium_page_title.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../data/estoque_repository.dart';
import '../../domain/estoque_catalogo.dart';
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
          data: (itens) {
            final grupos = agruparEstoquePorTipo(
              itens,
              (linha) => linha.item.tipo,
            );
            return ListView(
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
                if (grupos.isEmpty)
                  const _Estado(mensagem: 'Nenhum insumo no estoque.')
                else
                  for (final grupo in grupos) _GrupoSanfona(grupo: grupo),
                _AdicionarCategoria(
                  onPressed: () => _novaCategoria(context, ref),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _novaCategoria(BuildContext context, WidgetRef ref) async {
    final nome = await showDialog<String>(
      context: context,
      builder: (_) => const _NovaCategoriaDialog(),
    );
    if (nome == null || nome.isEmpty || !context.mounted) return;
    await showEstoqueItemSheet(context, ref, tipoInicial: nome);
  }
}

class _GrupoSanfona extends ConsumerStatefulWidget {
  const _GrupoSanfona({required this.grupo});

  final EstoqueGrupo<EstoqueItemComSaldo> grupo;

  @override
  ConsumerState<_GrupoSanfona> createState() => _GrupoSanfonaState();
}

class _GrupoSanfonaState extends ConsumerState<_GrupoSanfona> {
  bool _aberto = false;

  @override
  Widget build(BuildContext context) {
    final grupo = widget.grupo;
    final resumo = grupo.itens.take(4).toList();
    final restantes = grupo.itens.length - resumo.length;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      color: context.premiumSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.premiumCardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _aberto = !_aberto),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        grupo.tipo,
                        style: TextStyle(
                          color: context.premiumTextPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      _aberto ? Icons.expand_less : Icons.expand_more,
                      color: context.premiumTextSecondary,
                    ),
                  ],
                ),
              ),
            ),
            if (!_aberto) ...[
              for (final linha in resumo)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    _resumoProduto(linha),
                    style: TextStyle(color: context.premiumTextSecondary),
                  ),
                ),
              if (restantes > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    'e mais $restantes',
                    style: TextStyle(color: context.premiumTextTertiary),
                  ),
                ),
            ],
            if (_aberto) ...[
              for (final linha in grupo.itens) _ProdutoAberto(linha: linha),
              TextButton.icon(
                onPressed: () =>
                    showEstoqueItemSheet(context, ref, tipoInicial: grupo.tipo),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Adicionar produto'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProdutoAberto extends ConsumerWidget {
  const _ProdutoAberto({required this.linha});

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
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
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
          Text(
            _resumoProduto(linha),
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
                onPressed: () => showEstoqueItemSheet(context, ref, item: item),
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

class _AdicionarCategoria extends StatelessWidget {
  const _AdicionarCategoria({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 12),
      child: Center(
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(28),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.premiumSurface,
                  border: Border.all(color: context.premiumHairline),
                ),
                child: Icon(Icons.add, color: context.premiumTextPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                'Adicionar',
                style: TextStyle(color: context.premiumTextPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NovaCategoriaDialog extends StatefulWidget {
  const _NovaCategoriaDialog();

  @override
  State<_NovaCategoriaDialog> createState() => _NovaCategoriaDialogState();
}

class _NovaCategoriaDialogState extends State<_NovaCategoriaDialog> {
  final TextEditingController _nome = TextEditingController();

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  void _continuar() => Navigator.pop(context, _nome.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nova categoria'),
      content: TextField(
        controller: _nome,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Categoria',
          helperText: 'Se não existir, ela é criada ao salvar o produto.',
        ),
        onSubmitted: (_) => _continuar(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(onPressed: _continuar, child: const Text('Continuar')),
      ],
    );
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

String _resumoProduto(EstoqueItemComSaldo linha) {
  final dose = (linha.item.dose ?? '').trim();
  final saldo = estoqueRotuloSaldo(linha.saldo, linha.item.unidade);
  if (dose.isEmpty) return '${linha.item.nome} · $saldo';
  return '${linha.item.nome} · $dose · $saldo';
}
