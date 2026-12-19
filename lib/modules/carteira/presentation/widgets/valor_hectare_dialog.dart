import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:soloforte_app/core/contracts/opportunity_summary.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';

import '../../domain/carteira_potencial.dart';
import '../../domain/entities/categoria_global.dart';
import '../providers/carteira_providers.dart';

/// Linha sempre visível no cartão da categoria: mostra o valor por hectare
/// (ou que falta informar) e abre a edição com um toque.
class ValorHectareLinha extends StatelessWidget {
  const ValorHectareLinha({super.key, required this.categoria});

  final CategoriaGlobal categoria;

  @override
  Widget build(BuildContext context) {
    if (CarteiraPotencial.exigeValorDigitado(categoria.unidadeCodigo)) {
      return const SizedBox.shrink();
    }
    final valor = categoria.valorReferencia ?? 0;
    final nome = categoria.converteSacasHa ? 'Valor' : 'Quantidade';
    final rotulo = valor <= 0
        ? null
        : '${NumberFormat('#,##0.###', 'pt_BR').format(valor)} '
              '${categoria.unidadePorHa}';
    final cor = rotulo == null
        ? Colors.orange.shade800
        : Theme.of(context).colorScheme.primary;
    return TextButton.icon(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => ValorHectareDialog(categoria: categoria),
      ),
      style: TextButton.styleFrom(
        foregroundColor: cor,
        padding: EdgeInsets.zero,
        alignment: Alignment.centerLeft,
      ),
      icon: Icon(
        rotulo == null ? Icons.add_circle_outline : Icons.edit_outlined,
        size: 16,
      ),
      label: Text(
        rotulo == null
            ? 'Informar ${nome.toLowerCase()} por hectare'
            : '$nome por hectare: $rotulo',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Um campo só: o valor por hectare da categoria.
class ValorHectareDialog extends ConsumerStatefulWidget {
  const ValorHectareDialog({super.key, required this.categoria});

  final CategoriaGlobal categoria;

  @override
  ConsumerState<ValorHectareDialog> createState() => _ValorHectareDialogState();
}

class _ValorHectareDialogState extends ConsumerState<ValorHectareDialog> {
  late final TextEditingController _controller = TextEditingController(
    text:
        widget.categoria.valorReferencia?.toString().replaceAll('.', ',') ?? '',
  );
  String? _erro;
  bool _salvando = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    final valor = CategoriaGlobal.parseValorBr(_controller.text);
    if (valor == null || valor <= 0) {
      setState(() => _erro = 'Informe um valor maior que zero');
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      await ref
          .read(carteiraRepositoryProvider)
          .updateCategoria(widget.categoria.copyWith(valorReferencia: valor));
      if (!mounted) return;
      ref.invalidate(
        categoriasGlobaisProvider(LocalSessionIdentity.resolveUserId()),
      );
      ref.invalidate(clientOpportunitiesProvider);
      ref.invalidate(oportunidadesCarteiraOverviewProvider);
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _erro = 'Não conseguimos salvar. Tente de novo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.categoria.nome),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onSubmitted: (_) => _salvar(),
        decoration: InputDecoration(
          labelText: widget.categoria.converteSacasHa
              ? 'Valor por hectare'
              : 'Quantidade por hectare',
          prefixText: widget.categoria.converteSacasHa ? 'R\$ ' : null,
          suffixText: widget.categoria.converteSacasHa
              ? '/ha'
              : widget.categoria.unidadePorHa,
          helperText: 'Usado para calcular o potencial de cada produtor.',
          helperMaxLines: 2,
          errorText: _erro,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _salvando ? null : _salvar,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

/// Diz, na própria aba Oportunidades, o que está faltando para o gráfico:
/// categorias sem valor por hectare e produtores sem área.
class OportunidadesPendencias extends ConsumerWidget {
  const OportunidadesPendencias({super.key, required this.oportunidades});

  final List<OpportunitySummary> oportunidades;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categorias =
        ref
            .watch(
              categoriasGlobaisProvider(LocalSessionIdentity.resolveUserId()),
            )
            .valueOrNull ??
        const <CategoriaGlobal>[];
    final semValor = categorias
        .where(
          (c) => c.ativo && c.converteSacasHa && (c.valorReferencia ?? 0) <= 0,
        )
        .toList();
    final semArea = oportunidades
        .where((o) => o.areaHa <= 0)
        .map((o) => o.clientId)
        .toSet()
        .length;

    if (semValor.isEmpty && semArea == 0) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Falta para o gráfico ficar completo',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            for (final categoria in semValor) ...[
              const SizedBox(height: 8),
              Text(categoria.nome),
              ValorHectareLinha(categoria: categoria),
            ],
            if (semArea > 0) ...[
              const SizedBox(height: 8),
              Text(
                semArea == 1
                    ? '1 produtor sem área cadastrada em Clientes não soma.'
                    : '$semArea produtores sem área cadastrada em Clientes '
                          'não somam.',
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
