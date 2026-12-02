import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../ui/components/premium/premium_card.dart';
import '../../../../ui/components/premium/premium_page_title.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../domain/estoque_catalogo.dart';
import '../../domain/estoque_direcao.dart';
import '../providers/estoque_providers.dart';
import '../widgets/estoque_grupo_card.dart';
import '../widgets/estoque_item_sheet.dart';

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
          error: (error, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, kFabSafeArea),
            children: [
              const PremiumPageTitle(
                'Estoque',
                padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
              ),
              PremiumEmptyCard(
                icon: Icons.cloud_off_outlined,
                title: 'Não foi possível carregar o estoque',
                message: error is EstoqueRegraException
                    ? error.message
                    : 'Toque em Tentar de novo.',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => ref.invalidate(estoqueListaProvider),
                child: const Text('Tentar de novo'),
              ),
            ],
          ),
          data: (itens) {
            final grupos = agruparEstoquePorTipo(
              itens,
              (linha) => linha.item.tipo,
            );
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, kFabSafeArea),
              children: [
                const PremiumPageTitle(
                  'Estoque',
                  padding: EdgeInsets.fromLTRB(0, 12, 0, 4),
                ),
                Text(
                  'O que entrou, o que saiu e quanto resta.',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.premiumTextSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                if (grupos.isEmpty)
                  const PremiumEmptyCard(
                    icon: Icons.inventory_2_outlined,
                    title: 'Nada no estoque ainda.',
                    message: 'Toque em Adicionar produto.',
                  )
                else
                  for (final grupo in grupos)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: EstoqueGrupoCard(
                        key: ValueKey(grupo.tipo.toLowerCase()),
                        grupo: grupo,
                      ),
                    ),
                _AdicionarProduto(
                  onPressed: () => showEstoqueItemSheet(context, ref),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AdicionarProduto extends StatelessWidget {
  const _AdicionarProduto({required this.onPressed});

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
                'Adicionar produto',
                style: TextStyle(color: context.premiumTextPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
