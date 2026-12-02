import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/components/premium/premium_card.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../data/estoque_repository.dart';
import '../../domain/estoque_catalogo.dart';
import '../../domain/estoque_datas.dart';
import '../../domain/estoque_direcao.dart';
import '../../domain/estoque_saldo.dart';
import 'estoque_item_card.dart';
import 'estoque_item_sheet.dart';
import 'estoque_movimento_sheet.dart';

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
            for (final linha in grupo.itens)
              _LinhaFechada(
                linha: linha,
                onTap: () => showEstoqueMovimentoSheet(
                  context,
                  ref,
                  item: linha.item,
                  direcao: EstoqueDirecao.entrada,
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

/// Linha fechada. O toque abre o lançamento e não abre o grupo.
class _LinhaFechada extends StatelessWidget {
  const _LinhaFechada({required this.linha, required this.onTap});

  final EstoqueItemComSaldo linha;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            estoqueResumoProduto(linha),
            style: TextStyle(color: context.premiumTextSecondary, fontSize: 14),
          ),
        ),
      ),
    );
  }
}

/// `nome · saldo`. Saldo zero vira "acabou". Validade vencida acrescenta "vencido".
String estoqueResumoProduto(EstoqueItemComSaldo linha, {DateTime? hoje}) {
  final saldo = linha.saldo.abs() < EstoqueSaldo.epsilon
      ? 'acabou'
      : estoqueRotuloSaldo(linha.saldo, linha.item.unidade);
  final vencido = estoqueEstaVencido(linha.item.validade, hoje: hoje);
  if (vencido) return '${linha.item.nome} · $saldo · vencido';
  return '${linha.item.nome} · $saldo';
}
