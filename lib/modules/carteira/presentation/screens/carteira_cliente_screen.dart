import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import 'package:soloforte_app/core/extensions/context_extensions.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/ui/sheets/soloforte_sheet.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_lancamento.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/categoria_global.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/cliente_categoria.dart';
import 'package:soloforte_app/modules/carteira/presentation/providers/carteira_providers.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/categoria_form_dialog.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/carteira_module_scaffold.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/carteira_segment_bar.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/lancamento_form_dialog.dart';

class CarteiraClienteScreen extends ConsumerWidget {
  const CarteiraClienteScreen({super.key, required this.clienteId});

  final String clienteId;
  static const Uuid _uuid = Uuid();

  String get _userId => LocalSessionIdentity.resolveUserId();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = _userId;
    if (userId.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Entre na sua conta para continuar.')),
      );
    }

    final clienteAsync = ref.watch(carteiraClienteByIdProvider(clienteId));
    final categoriasAsync = ref.watch(categoriasGlobaisProvider(userId));
    final registrosAsync = ref.watch(
      categoriasClienteProvider((userId: userId, clienteId: clienteId)),
    );

    return CarteiraModuleScaffold(
      title: clienteAsync.when(
        data: (cliente) => cliente?.name ?? 'Cliente',
        loading: () => 'Carteira do Cliente',
        error: (_, __) => 'Carteira do Cliente',
      ),
      forceSegment: CarteiraSegment.clientes,
      body: categoriasAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Não conseguimos carregar as categorias. Tente de novo.')),
        data: (categorias) {
          if (categorias.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.category_outlined,
                      size: 48,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Nenhuma categoria ativa',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Crie uma categoria para registrar oportunidades deste cliente.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _criarCategoria(context, ref, userId),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Nova categoria'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => context.go(AppRoutes.carteira),
                      child: const Text('Ir para Carteira'),
                    ),
                  ],
                ),
              ),
            );
          }

          return registrosAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) =>
                const Center(child: Text('Não conseguimos carregar os registros. Tente de novo.')),
            data: (registros) {
              final registrosByCategoria = <String, ClienteCategoria>{
                for (final r in registros) r.categoriaId: r,
              };
              final clienteNome = clienteAsync.valueOrNull?.name ?? 'Cliente';

              return ListView.builder(
                padding: EdgeInsets.only(
                  top: 8,
                  bottom: context.fabSafeBottomPadding,
                ),
                itemCount: categorias.length,
                itemBuilder: (context, index) {
                  final categoria = categorias[index];
                  final registro = registrosByCategoria[categoria.id];
                  return _CategoriaClienteItem(
                    categoria: categoria,
                    clienteId: clienteId,
                    clienteNome: clienteNome,
                    clientAreaHa: clienteAsync.valueOrNull?.areaTotal ?? 0.0,
                    registroLegado: registro,
                    onEditLegado: () => _editRegistro(
                      context,
                      ref,
                      userId: userId,
                      categoria: categoria,
                      registroAtual: registro,
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editRegistro(
    BuildContext context,
    WidgetRef ref, {
    required String userId,
    required CategoriaGlobal categoria,
    required ClienteCategoria? registroAtual,
  }) async {
    final result = await showDialog<_EditResult>(
      context: context,
      builder: (_) => _EditPercentualDialog(registro: registroAtual),
    );
    if (result == null) return;

    final novoRegistro = ClienteCategoria(
      id: registroAtual?.id ?? _uuid.v4(),
      userId: userId,
      clienteId: clienteId,
      categoriaId: categoria.id,
      percentualFechado: result.percentual,
      observacao: result.observacao,
      updatedAt: DateTime.now(),
    );

    await ref
        .read(carteiraRepositoryProvider)
        .upsertClienteCategoria(novoRegistro);
    ref.invalidate(
      categoriasClienteProvider((userId: userId, clienteId: clienteId)),
    );
    ref.invalidate(todosRegistrosProvider(userId));
  }

  Future<void> _criarCategoria(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final result = await showSoloForteSheet<CategoriaFormResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      useSafeArea: false,
      builder: (_) => CategoriaFormDialog(userId: userId),
    );
    if (result == null) return;

    final now = DateTime.now();
    final categorias = await ref
        .read(carteiraRepositoryProvider)
        .getCategorias(userId);
    final nova = CategoriaGlobal(
      id: const Uuid().v4(),
      userId: userId,
      nome: result.nome,
      cor: result.corHex,
      ativo: true,
      ordem: categorias.length,
      unidadeCodigo: result.unidadeCodigo,
      unidadeLabel: result.unidadeLabel,
      converteSacasHa: result.converteSacasHa,
      valorReferencia: result.valorReferencia,
      createdAt: now,
      updatedAt: now,
    );

    await ref.read(carteiraRepositoryProvider).saveCategoria(nova);
    ref.invalidate(categoriasGlobaisProvider(userId));
    ref.invalidate(todosRegistrosProvider(userId));
  }
}

class _CategoriaClienteItem extends ConsumerStatefulWidget {
  const _CategoriaClienteItem({
    required this.categoria,
    required this.clienteId,
    required this.clienteNome,
    required this.clientAreaHa,
    required this.registroLegado,
    required this.onEditLegado,
  });

  final CategoriaGlobal categoria;
  final String clienteId;
  final String clienteNome;
  final double clientAreaHa;
  final ClienteCategoria? registroLegado;
  final VoidCallback onEditLegado;

  @override
  ConsumerState<_CategoriaClienteItem> createState() =>
      _CategoriaClienteItemState();
}

class _CategoriaClienteItemState extends ConsumerState<_CategoriaClienteItem> {
  static String _qtd(double v) => NumberFormat('#,##0.#', 'pt_BR').format(v);

  bool _historicoExpandido = false;

  Color _parseCor(String hex) {
    try {
      final h = hex.replaceAll('#', '');
      return Color(int.parse('FF$h', radix: 16));
    } catch (_) {
      return Colors.grey;
    }
  }

  Future<void> _abrirLancamento({CarteiraLancamento? lancamento}) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LancamentoFormDialog(
        categoria: widget.categoria,
        clienteId: widget.clienteId,
        clienteNome: widget.clienteNome,
        clientAreaHa: widget.clientAreaHa,
        lancamentoExistente: lancamento,
      ),
    );

    if (!mounted || saved != true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          lancamento == null
              ? 'Lançamento registrado com sucesso.'
              : 'Lançamento atualizado com sucesso.',
        ),
      ),
    );
  }

  Future<void> _excluirLancamento(
    CarteiraLancamento lancamento,
    String descricao,
  ) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir lançamento?'),
        content: Text(
          '$descricao\n\nEle deixa de contar nos totais desta categoria.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red[700]),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      // Soft delete (ADR-051): o lançamento sai das contas e sincroniza.
      await ref
          .read(carteiraRepositoryProvider)
          .deleteLancamento(lancamento.id, lancamento.userId);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Não foi possível excluir. Tente de novo.')),
      );
      return;
    }
    if (!mounted) return;
    invalidarAposLancamento(
      ref,
      clienteId: widget.clienteId,
      categoriaId: widget.categoria.id,
    );
    messenger.showSnackBar(
      const SnackBar(content: Text('Lançamento excluído.')),
    );
  }

  String _rotuloTipoFechamento(CarteiraLancamento lancamento) {
    switch (lancamento.tipoFechamento) {
      case TipoFechamento.vendido:
        return 'Vendido';
      case TipoFechamento.perdido:
        final concorrente = (lancamento.nomeConcorrente ?? '').trim();
        return concorrente.isEmpty
            ? 'Perdido p/ conc.'
            : 'Perdido p/ conc. ($concorrente)';
      case null:
        return 'Fechamento pendente';
    }
  }

  String _rotuloLancamento(CarteiraLancamento lancamento) {
    if (lancamento.tipoFechamento == TipoFechamento.perdido) {
      final pct = lancamento.closedPercent % 1 == 0
          ? lancamento.closedPercent.toInt().toString()
          : lancamento.closedPercent.toStringAsFixed(1);
      return '$pct%';
    }
    if (lancamento.quantidade > 0) {
      final qtd = lancamento.quantidade % 1 == 0
          ? lancamento.quantidade.toInt().toString()
          : lancamento.quantidade.toStringAsFixed(2);
      if (lancamento.closedPercent > 0) {
        final pct = lancamento.closedPercent % 1 == 0
            ? lancamento.closedPercent.toInt().toString()
            : lancamento.closedPercent.toStringAsFixed(1);
        return '${widget.categoria.rotuloTotal(qtd)} ($pct%)';
      }
      return widget.categoria.rotuloTotal(qtd);
    }
    if (lancamento.closedPercent > 0) {
      final pct = lancamento.closedPercent % 1 == 0
          ? lancamento.closedPercent.toInt().toString()
          : lancamento.closedPercent.toStringAsFixed(1);
      return '$pct% fechado';
    }
    return 'Em negociação';
  }

  @override
  Widget build(BuildContext context) {
    final cor = _parseCor(widget.categoria.cor);

    final metaAsync = ref.watch(metaCategoriaProvider(widget.categoria.id));
    final realizadoAsync = ref.watch(
      realizadoClienteCategoriaProvider((
        clienteId: widget.clienteId,
        categoriaId: widget.categoria.id,
      )),
    );
    final closedPctAsync = ref.watch(
      closedPercentClienteCategoriaProvider((
        clienteId: widget.clienteId,
        categoriaId: widget.categoria.id,
      )),
    );
    final lancamentosAsync = ref.watch(
      lancamentosSafraProvider((
        categoriaId: widget.categoria.id,
        clienteId: widget.clienteId,
      )),
    );

    final meta = metaAsync.valueOrNull;
    final realizado = realizadoAsync.valueOrNull ?? 0.0;
    final pct = closedPctAsync.valueOrNull ?? 0.0;
    final totalHistorico = lancamentosAsync.valueOrNull?.length ?? 0;
    final pctPerdido = CarteiraLancamento.somarPercentualPerdido(
      lancamentosAsync.valueOrNull ?? const [],
    ).clamp(0.0, 100.0);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onLongPress: widget.onEditLegado,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: cor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.categoria.nome,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _abrirLancamento,
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('Lançamento'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
              if (meta != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Meta total: ${widget.categoria.rotuloTotal(_qtd(meta.quantidade))}  ·  Realizado: ${_qtd(realizado)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct / 100.0,
                          backgroundColor: context.isPremiumDark ? context.premiumHairline : Colors.grey[200],
                          color: cor,
                          minHeight: 6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${pct.toStringAsFixed(0)}% fechado',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ] else if (pct > 0) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct / 100.0,
                          backgroundColor: context.isPremiumDark ? context.premiumHairline : Colors.grey[200],
                          color: cor,
                          minHeight: 6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${pct.toStringAsFixed(0)}% fechado',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'Sem meta definida',
                    style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                  ),
                ),
              if (pctPerdido > 0) ...[
                const SizedBox(height: 4),
                Text(
                  '${pctPerdido.toStringAsFixed(0)}% perdido p/ concorrência'
                  '  ·  ${(100 - pct).clamp(0.0, 100.0).toStringAsFixed(0)}% em aberto',
                  style: TextStyle(fontSize: 12, color: Colors.red[700]),
                ),
              ],
              if (widget.registroLegado != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Legado: ${widget.registroLegado!.percentualFechado}% fechado'
                  '${(widget.registroLegado!.observacao ?? '').trim().isNotEmpty ? ' · ${widget.registroLegado!.observacao}' : ''}',
                  style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                ),
              ],
              const SizedBox(height: 4),
              InkWell(
                onTap: () =>
                    setState(() => _historicoExpandido = !_historicoExpandido),
                child: Row(
                  children: [
                    Icon(
                      _historicoExpandido
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 16,
                      color: Colors.grey[500],
                    ),
                    Text(
                      'Histórico ($totalHistorico)',
                      style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
              if (_historicoExpandido)
                lancamentosAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: LinearProgressIndicator(),
                  ),
                  error: (_, __) => const SizedBox.shrink(),
                  data: (lancamentos) {
                    if (lancamentos.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.only(left: 18, top: 4),
                        child: Text(
                          'Nenhum lançamento registrado',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[400],
                          ),
                        ),
                      );
                    }

                    return Padding(
                      padding: const EdgeInsets.only(left: 18, top: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: lancamentos.map((l) {
                          final d = l.dataLancamento;
                          final fmt =
                              '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
                          final valorLabel = _rotuloLancamento(l);
                          final fechamentoLabel = _rotuloTipoFechamento(l);
                          final motivo = (l.motivoFechamento ?? '').trim();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    '$fmt · $valorLabel · $fechamentoLabel'
                                    '${l.observacao != null ? ' · ${l.observacao}' : ''}'
                                    '${motivo.isNotEmpty ? ' · $motivo' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Editar lançamento',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                    color: Colors.grey[600],
                                  ),
                                  onPressed: () =>
                                      _abrirLancamento(lancamento: l),
                                ),
                                IconButton(
                                  tooltip: 'Excluir lançamento',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                    color: Colors.red[700],
                                  ),
                                  onPressed: () => _excluirLancamento(
                                    l,
                                    '$fmt · $valorLabel · $fechamentoLabel',
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditPercentualDialog extends StatefulWidget {
  const _EditPercentualDialog({required this.registro});

  final ClienteCategoria? registro;

  @override
  State<_EditPercentualDialog> createState() => _EditPercentualDialogState();
}

class _EditPercentualDialogState extends State<_EditPercentualDialog> {
  late int _percentual;
  late final TextEditingController _percentualController;
  late final TextEditingController _observacaoController;

  @override
  void initState() {
    super.initState();
    _percentual = widget.registro?.percentualFechado ?? 0;
    _percentualController = TextEditingController(text: '$_percentual');
    _observacaoController = TextEditingController(
      text: widget.registro?.observacao ?? '',
    );
  }

  @override
  void dispose() {
    _percentualController.dispose();
    _observacaoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Atualizar fechamento'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _percentualController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Percentual (0-100)'),
            onChanged: (value) {
              final parsed = int.tryParse(value);
              if (parsed == null) return;
              final clamped = parsed.clamp(0, 100);
              setState(() => _percentual = clamped);
            },
          ),
          const SizedBox(height: 12),
          Slider(
            value: _percentual.toDouble(),
            min: 0,
            max: 100,
            divisions: 100,
            label: '$_percentual%',
            onChanged: (value) {
              final v = value.round();
              setState(() {
                _percentual = v;
                _percentualController.text = '$v';
              });
            },
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _observacaoController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Observação (opcional)',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = int.tryParse(_percentualController.text.trim());
            if (parsed == null || parsed < 0 || parsed > 100) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Digite um percentual de 0 a 100.'),
                ),
              );
              return;
            }

            final obs = _observacaoController.text.trim();
            Navigator.of(context).pop(
              _EditResult(
                percentual: parsed,
                observacao: obs.isEmpty ? null : obs,
              ),
            );
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

class _EditResult {
  const _EditResult({required this.percentual, required this.observacao});

  final int percentual;
  final String? observacao;
}
