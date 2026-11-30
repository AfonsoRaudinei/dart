import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/components/premium/premium_card.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../data/estoque_repository.dart';
import '../../domain/estoque_catalogo.dart';
import 'estoque_item_card.dart';
import 'estoque_item_sheet.dart';

/// Uma categoria em sanfona. Fechada, mostra uma linha por produto.
class EstoqueGrupoCard extends ConsumerStatefulWidget {
  const EstoqueGrupoCard({super.key, required this.grupo});

  final EstoqueGrupo<EstoqueItemComSaldo> grupo;

  @override
  ConsumerState<EstoqueGrupoCard> createState() => _EstoqueGrupoCardState();
}

class _EstoqueGrupoCardState extends ConsumerState<EstoqueGrupoCard> {
  bool _aberto = false;

  @override
  Widget build(BuildContext context) {
    final grupo = widget.grupo;
    final resumo = grupo.itens.take(4).toList();
    final restantes = grupo.itens.length - resumo.length;
    return PremiumCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _aberto,
            child: InkWell(
              borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
              onTap: () => setState(() => _aberto = !_aberto),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    const PremiumIconSquare(icon: Icons.inventory_2_outlined),
                    const SizedBox(width: 12),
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
          ),
          if (!_aberto) ...[
            for (final linha in resumo)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  estoqueResumoProduto(linha),
                  style: TextStyle(
                    color: context.premiumTextSecondary,
                    fontSize: 14,
                  ),
                ),
              ),
            if (restantes > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'e mais $restantes',
                  style: TextStyle(
                    color: context.premiumTextTertiary,
                    fontSize: 13,
                  ),
                ),
              ),
          ] else ...[
            for (final linha in grupo.itens) ...[
              const SizedBox(height: 8),
              Container(
                height: PremiumTokens.hairlineThickness,
                color: context.premiumHairline,
              ),
              const SizedBox(height: 12),
              EstoqueItemCard(key: ValueKey(linha.item.id), linha: linha),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    showEstoqueItemSheet(context, ref, tipoInicial: grupo.tipo),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Adicionar produto'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// `nome · dose · saldo`. A dose some quando estiver vazia.
String estoqueResumoProduto(EstoqueItemComSaldo linha) {
  final dose = (linha.item.dose ?? '').trim();
  final saldo = estoqueRotuloSaldo(linha.saldo, linha.item.unidade);
  if (dose.isEmpty) return '${linha.item.nome} · $saldo';
  return '${linha.item.nome} · $dose · $saldo';
}
