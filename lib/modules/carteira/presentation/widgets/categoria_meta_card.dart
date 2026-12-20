import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import 'package:uuid/uuid.dart';

import '../../domain/carteira_potencial.dart';
import '../../domain/entities/carteira_meta.dart';
import '../../domain/entities/categoria_global.dart';
import '../providers/carteira_providers.dart';
import 'valor_hectare_dialog.dart';

String _formatarTotal(CategoriaGlobal categoria, double valor) {
  final padrao = categoria.unidadeTotal == r'R$' ? '#,##0' : '#,##0.#';
  return categoria.rotuloTotal(NumberFormat(padrao, 'pt_BR').format(valor));
}

/// Cartão da categoria: meta, vendido, falta e potencial, sempre com os
/// mesmos nomes (ver `docs/CARTEIRA_CALCULOS.md`).
class CategoriaMetaCard extends ConsumerWidget {
  const CategoriaMetaCard({
    super.key,
    required this.categoria,
    required this.meta,
    required this.valorGrao,
    required this.podeEditarMeta,
    required this.onEditCategoria,
    required this.onDesativarCategoria,
  });

  final CategoriaGlobal categoria;
  final CarteiraMeta? meta;
  final double valorGrao;
  final bool podeEditarMeta;
  final VoidCallback onEditCategoria;
  final VoidCallback onDesativarCategoria;

  Color _parseCor(String hex) {
    try {
      return Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
    } catch (_) {
      return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cor = _parseCor(categoria.cor);
    final secundario = TextStyle(fontSize: 12, color: Colors.grey[600]);
    final resumo = ref
        .watch(
          resumoRealizadoProvider((clienteId: null, categoriaId: categoria.id)),
        )
        .valueOrNull;
    final clientes = ref.watch(carteiraClientesProvider).valueOrNull;

    final semPorHectare = CarteiraPotencial.exigeValorDigitado(
      categoria.unidadeCodigo,
    );
    final valorPorHa = categoria.valorReferencia ?? 0;
    final area =
        clientes?.fold<double>(0, (soma, c) => soma + c.areaTotal) ?? 0;
    final potencial = semPorHectare || valorPorHa <= 0 || area <= 0
        ? null
        : area * valorPorHa;

    final metaQtd = meta?.quantidade;
    final equivalente = categoria.rotuloEquivalenteSacasHa(valorGrao);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    categoria.nome,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: Icon(
                    // icone-acao: abre o menu da categoria
                    Icons.more_vert,
                    size: 18,
                    color: Colors.grey[600],
                  ),
                  tooltip: 'Mais ações da categoria',
                  onSelected: (value) => value == 'editar'
                      ? onEditCategoria()
                      : onDesativarCategoria(),
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'editar',
                      child: Text('Editar categoria'),
                    ),
                    PopupMenuItem(
                      value: 'desativar',
                      child: Text('Desativar categoria'),
                    ),
                  ],
                ),
              ],
            ),
            _MetaSafraField(
              categoria: categoria,
              meta: meta,
              enabled: podeEditarMeta,
            ),
            if (metaQtd != null && resumo != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (resumo.percentualDaMeta(metaQtd) / 100).clamp(0.0, 1.0),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                backgroundColor: context.isPremiumDark
                    ? context.premiumHairline
                    : Colors.grey[200],
                color: cor,
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text(
                      'Vendido ${_formatarTotal(categoria, resumo.vendido)} '
                      '(${NumberFormat('#,##0.#', 'pt_BR').format(resumo.percentualDaMeta(metaQtd))}%)',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      resumo.vendido >= metaQtd
                          ? 'Meta atingida'
                          : 'Falta ${_formatarTotal(categoria, metaQtd - resumo.vendido)}',
                      style: secundario.copyWith(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
            const Divider(height: 20),
            if (potencial != null) ...[
              Text(
                'Potencial dos produtores: '
                '${_formatarTotal(categoria, potencial)}',
                style: const TextStyle(fontSize: 13),
              ),
              Text(
                '${NumberFormat('#,##0', 'pt_BR').format(area)} ha cadastrados',
                style: secundario,
              ),
            ],
            ValorHectareLinha(categoria: categoria),
            if (equivalente != null)
              Text('$equivalente (custo por hectare)', style: secundario),
            if (semPorHectare)
              Text(
                'O valor vendido é digitado em cada lançamento.',
                style: secundario,
              ),
            if ((resumo?.perdido ?? 0) > 0)
              Text(
                'Perdido para concorrente: '
                '${_formatarTotal(categoria, resumo!.perdido)}',
                style: TextStyle(fontSize: 12, color: Colors.red[700]),
              ),
            if ((resumo?.produtoresSemBase ?? 0) > 0)
              Text(
                'Falta informar área ou valor por hectare: '
                '${resumo!.produtoresSemBase} produtor(es) fora do vendido.',
                style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
              ),
            if (metaQtd != null && potencial != null && metaQtd > potencial)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 8, right: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'A meta é maior que o potencial cadastrado. Revise o valor '
                  'por hectare ou a área dos produtores.',
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MetaSafraField extends ConsumerStatefulWidget {
  const _MetaSafraField({
    required this.categoria,
    required this.meta,
    required this.enabled,
  });

  final CategoriaGlobal categoria;
  final CarteiraMeta? meta;
  final bool enabled;

  @override
  ConsumerState<_MetaSafraField> createState() => _MetaSafraFieldState();
}

class _MetaSafraFieldState extends ConsumerState<_MetaSafraField> {
  late final TextEditingController _controller;
  bool _editando = false;
  bool _salvando = false;
  String? _erro;

  String get _userId => LocalSessionIdentity.resolveUserId();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _iniciar() {
    final quantidade = widget.meta?.quantidade;
    _controller.text = quantidade == null
        ? ''
        : CategoriaGlobal.textoParaEdicao(quantidade);
    setState(() {
      _editando = true;
      _erro = null;
    });
  }

  void _cancelar() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _editando = false;
      _erro = null;
    });
  }

  Future<void> _salvar() async {
    final quantidade = CategoriaGlobal.parseValorBr(_controller.text);
    if (quantidade == null || quantidade <= 0) {
      setState(() => _erro = 'Digite uma quantidade válida.');
      return;
    }
    if (_userId.isEmpty) {
      setState(() => _erro = 'Entre na sua conta para continuar.');
      return;
    }

    final safra = await ref.read(safraAtivaProvider.future);
    if (safra == null) {
      if (mounted) setState(() => _erro = 'Nenhuma safra ativa');
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final repo = ref.read(carteiraRepositoryProvider);
      final existente = widget.meta;
      final meta = CarteiraMeta(
        id: existente?.id ?? const Uuid().v4(),
        userId: _userId,
        safraId: safra.id,
        categoriaId: widget.categoria.id,
        quantidade: quantidade,
        createdAt: existente?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      if (existente != null) {
        await repo.updateMeta(meta);
      } else {
        await repo.saveMeta(meta);
      }
      ref.invalidate(metasSafraAtivaProvider);
      ref.invalidate(metaCategoriaProvider(widget.categoria.id));
      ref.invalidate(clientOpportunitiesProvider);
      if (mounted) {
        setState(() => _editando = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não deu para salvar a meta. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_editando) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  enabled: !_salvando,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _salvar(),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Meta da safra',
                    suffixText: widget.categoria.unidadeTotal,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              IconButton(
                icon: _salvando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    // icone-acao: salva a meta
                    : const Icon(Icons.check, size: 18),
                onPressed: _salvando ? null : _salvar,
                visualDensity: VisualDensity.compact,
                tooltip: 'Salvar meta',
              ),
              IconButton(
                // icone-acao: cancela a edição
                icon: const Icon(Icons.close, size: 18),
                onPressed: _salvando ? null : _cancelar,
                visualDensity: VisualDensity.compact,
                tooltip: 'Cancelar',
              ),
            ],
          ),
          if (_erro != null)
            Text(
              _erro!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
        ],
      );
    }

    final meta = widget.meta;
    return Row(
      children: [
        Expanded(
          child: meta == null
              ? Text(
                  'Sem meta definida',
                  style: TextStyle(fontSize: 15, color: Colors.grey[600]),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Minha meta nesta safra',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                    Text(
                      _formatarTotal(widget.categoria, meta.quantidade),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
        if (widget.enabled)
          IconButton(
            // icone-acao: edita a meta
            icon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: _iniciar,
            visualDensity: VisualDensity.compact,
            color: Colors.grey[600],
            tooltip: 'Editar meta',
          ),
      ],
    );
  }
}
