import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import '../../../../core/session/local_session_identity.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../domain/carteira_potencial.dart';
import '../../domain/entities/carteira_lancamento.dart';
import '../../domain/entities/categoria_global.dart';
import '../providers/carteira_providers.dart';
import 'carteira_keyboard_dismiss.dart';
import 'tipo_fechamento_toggle.dart';
import 'valor_hectare_dialog.dart';

/// Dialog para registrar um lançamento de realizado.
///
/// Um lançamento representa uma quantidade vendida para um cliente
/// em uma categoria na safra ativa.
class LancamentoFormDialog extends ConsumerStatefulWidget {
  final CategoriaGlobal categoria;
  final String clienteId;
  final String clienteNome;
  final double clientAreaHa;
  final CarteiraLancamento? lancamentoExistente;

  const LancamentoFormDialog({
    super.key,
    required this.categoria,
    required this.clienteId,
    required this.clienteNome,
    required this.clientAreaHa,
    this.lancamentoExistente,
  });

  bool get emEdicao => lancamentoExistente != null;

  @override
  ConsumerState<LancamentoFormDialog> createState() =>
      _LancamentoFormDialogState();
}

class _LancamentoFormDialogState extends ConsumerState<LancamentoFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  final _percentController = TextEditingController();
  final _valorController = TextEditingController();
  final _observacaoController = TextEditingController();
  final _nomeConcorrenteController = TextEditingController();
  final _motivoFechamentoController = TextEditingController();
  DateTime _dataLancamento = DateTime.now();
  DateTime? _dataFechamento;
  TipoFechamento? _tipoFechamento;
  bool _salvando = false;
  String? _mensagemErro;
  String? _erroTipoFechamento;

  String get _userId => LocalSessionIdentity.resolveUserId();

  @override
  void initState() {
    super.initState();
    final existing = widget.lancamentoExistente;
    if (existing == null) return;

    final pct = existing.closedPercent;
    _percentController.text = pct % 1 == 0
        ? pct.toInt().toString()
        : pct.toStringAsFixed(1);
    if (existing.quantidade > 0) {
      _valorController.text = CategoriaGlobal.textoParaEdicao(
        existing.quantidade,
      );
    }
    _dataLancamento = existing.dataLancamento;
    _dataFechamento = existing.dataFechamento;
    _tipoFechamento = existing.tipoFechamento;
    _observacaoController.text = existing.observacao ?? '';
    _nomeConcorrenteController.text = existing.nomeConcorrente ?? '';
    _motivoFechamentoController.text = existing.motivoFechamento ?? '';
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _percentController.dispose();
    _valorController.dispose();
    _observacaoController.dispose();
    _nomeConcorrenteController.dispose();
    _motivoFechamentoController.dispose();
    super.dispose();
  }

  Future<void> _pickData() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dataLancamento,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _dataLancamento = picked);
    }
  }

  Future<void> _pickDataFechamento() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dataFechamento ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _dataFechamento = picked);
    }
  }

  void _fecharDialog([bool? result]) {
    CarteiraKeyboardDismiss.dismiss();
    Navigator.of(context).pop(result);
  }

  void _rolarParaTopo() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Future<void> _salvar() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _mensagemErro = null;
      _erroTipoFechamento = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      if (_tipoFechamento == null) {
        setState(
          () => _erroTipoFechamento =
              'Selecione se foi vendido ou perdido para a concorrência.',
        );
      } else if (_tipoFechamento == TipoFechamento.perdido &&
          _nomeConcorrenteController.text.trim().isEmpty) {
        setState(
          () => _mensagemErro =
              'Informe o nome do concorrente que levou o negócio.',
        );
      }
      _rolarParaTopo();
      return;
    }

    if (_tipoFechamento == null) {
      setState(
        () => _erroTipoFechamento =
            'Selecione se foi vendido ou perdido para a concorrência.',
      );
      _rolarParaTopo();
      return;
    }

    final percent = double.parse(
      _percentController.text.trim().replaceAll(',', '.'),
    );

    final nomeConcorrente = _nomeConcorrenteController.text.trim();
    final regraErro = CarteiraLancamento.validarRegrasFechamento(
      closedPercent: percent,
      tipoFechamento: _tipoFechamento,
      nomeConcorrente: nomeConcorrente,
    );
    if (regraErro != null) {
      setState(() => _mensagemErro = regraErro);
      _rolarParaTopo();
      return;
    }

    if (!_digitaValor && (_categoria.valorReferencia ?? 0) <= 0) {
      setState(
        () => _mensagemErro =
            'Informe o valor por hectare da categoria para registrar.',
      );
      _rolarParaTopo();
      return;
    }

    if (_userId.isEmpty) {
      setState(() => _mensagemErro = 'Entre na sua conta para continuar.');
      return;
    }

    final doProdutor = await ref.read(
      lancamentosSafraProvider((
        categoriaId: widget.categoria.id,
        clienteId: widget.clienteId,
      )).future,
    );
    final disponivel = CarteiraLancamento.percentualDisponivel(
      doProdutor,
      ignorarId: widget.lancamentoExistente?.id,
    );
    if (percent > disponivel + 0.001) {
      if (!mounted) return;
      setState(
        () => _mensagemErro =
            'Só restam ${_formatQuantidade(disponivel)}% para lançar nesta '
            'categoria (vendido + perdido não passa de 100%).',
      );
      _rolarParaTopo();
      return;
    }

    setState(() => _salvando = true);
    try {
      final repo = ref.read(carteiraRepositoryProvider);
      final safra = await repo.ensureSafraAtiva(_userId);
      ref.invalidate(safraAtivaProvider);

      final closedPercent = percent.clamp(0.0, 100.0);
      final potencial = CarteiraPotencial.doProdutor(
        areaHa: widget.clientAreaHa,
        valorPorHa: _categoria.valorReferencia,
        unidadeCodigo: widget.categoria.unidadeCodigo,
      );
      final quantidade = _digitaValor
          ? CategoriaGlobal.parseValorBr(_valorController.text) ?? 0.0
          : CarteiraLancamento.derivarQuantidade(
              metaQuantidade: potencial ?? 0,
              closedPercent: closedPercent,
            );
      final motivoFechamento = _motivoFechamentoController.text.trim();
      final isPerdido = _tipoFechamento == TipoFechamento.perdido;
      final existente = widget.lancamentoExistente;
      final agora = DateTime.now();
      final lancamento = CarteiraLancamento.sanitizarCamposConcorrente(
        CarteiraLancamento(
          id: existente?.id ?? const Uuid().v4(),
          userId: _userId,
          safraId: safra.id,
          categoriaId: widget.categoria.id,
          clienteId: widget.clienteId,
          quantidade: quantidade,
          closedPercent: closedPercent,
          observacao: _observacaoController.text.trim().isEmpty
              ? null
              : _observacaoController.text.trim(),
          tipoFechamento: _tipoFechamento,
          nomeConcorrente: isPerdido && nomeConcorrente.isNotEmpty
              ? nomeConcorrente
              : null,
          motivoFechamento: isPerdido && motivoFechamento.isNotEmpty
              ? motivoFechamento
              : null,
          dataFechamento: isPerdido ? _dataFechamento : null,
          dataLancamento: _dataLancamento,
          createdAt: existente?.createdAt ?? agora,
          updatedAt: existente != null ? agora : null,
        ),
      );
      await repo.saveLancamento(lancamento);

      invalidarAposLancamento(
        ref,
        clienteId: widget.clienteId,
        categoriaId: widget.categoria.id,
      );

      if (mounted) {
        _fecharDialog(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _mensagemErro = 'Erro ao salvar lançamento: $e');
        _rolarParaTopo();
      }
    } finally {
      if (mounted) {
        setState(() => _salvando = false);
      }
    }
  }

  /// Categoria atualizada: o valor por hectare pode ser informado aqui.
  CategoriaGlobal get _categoria =>
      ref
          .read(categoriasGlobaisProvider(_userId))
          .valueOrNull
          ?.where((c) => c.id == widget.categoria.id)
          .firstOrNull ??
      widget.categoria;

  bool get _digitaValor =>
      CarteiraPotencial.exigeValorDigitado(widget.categoria.unidadeCodigo);

  String? _validarPercentual(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return 'Informe o percentual fechado (0 a 100)';
    }
    final percent = double.tryParse(text.replaceAll(',', '.'));
    if (percent == null || percent < 0.0 || percent > 100.0) {
      return 'Use um valor entre 0 e 100';
    }
    return CarteiraLancamento.validarRegrasFechamento(
      closedPercent: percent,
      tipoFechamento: _tipoFechamento,
      // O nome do concorrente é validado no próprio campo.
      nomeConcorrente: '-',
    );
  }

  void _onTipoFechamentoChanged(TipoFechamento? value) {
    setState(() {
      _tipoFechamento = value;
      _erroTipoFechamento = null;
      if (value != TipoFechamento.perdido) {
        _nomeConcorrenteController.clear();
        _motivoFechamentoController.clear();
        _dataFechamento = null;
      }
    });
    if (_percentController.text.trim().isNotEmpty) {
      _formKey.currentState?.validate();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(categoriasGlobaisProvider(_userId));
    final faltaValorPorHa =
        !_digitaValor && (_categoria.valorReferencia ?? 0) <= 0;
    final cor = _parseCor(widget.categoria.cor);
    final potencial = CarteiraPotencial.doProdutor(
      areaHa: widget.clientAreaHa,
      valorPorHa: _categoria.valorReferencia,
      unidadeCodigo: widget.categoria.unidadeCodigo,
    );
    final perdido = _tipoFechamento == TipoFechamento.perdido;
    final lancados = ref
        .watch(
          lancamentosSafraProvider((
            categoriaId: widget.categoria.id,
            clienteId: widget.clienteId,
          )),
        )
        .valueOrNull;
    final disponivel = CarteiraLancamento.percentualDisponivel(
      lancados ?? const [],
      ignorarId: widget.lancamentoExistente?.id,
    );
    final outros = (lancados ?? const <CarteiraLancamento>[]).where(
      (l) => l.id != widget.lancamentoExistente?.id,
    );
    final vendidoAntes = CarteiraLancamento.somarPercentualVendido(outros);
    final perdidoAntes = CarteiraLancamento.somarPercentualPerdido(outros);
    final jaLancado = vendidoAntes + perdidoAntes <= 0
        ? ''
        : ' (${_formatQuantidade(vendidoAntes)}% vendido, '
              '${_formatQuantidade(perdidoAntes)}% perdido)';
    final fmt =
        '${_dataLancamento.day.toString().padLeft(2, '0')}/'
        '${_dataLancamento.month.toString().padLeft(2, '0')}/'
        '${_dataLancamento.year}';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return AlertDialog(
      backgroundColor: context.premiumSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      // Sem largura mínima o AlertDialog encolhe ao tamanho intrínseco do
      // conteúdo e o formulário fica apertado; o teto é a tela menos o inset.
      constraints: const BoxConstraints(minWidth: 560, maxWidth: 560),
      title: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.categoria.nome,
              style: const TextStyle(fontSize: 15),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_mensagemErro != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    _mensagemErro!,
                    style: TextStyle(color: Colors.red.shade800, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (faltaValorPorHa)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ValorHectareLinha(categoria: _categoria),
                )
              else if (!_digitaValor)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    potencial == null
                        ? 'Falta informar a área do produtor. O % é salvo, '
                              'mas não vira valor ainda.'
                        : 'Potencial deste produtor: '
                              '${widget.categoria.rotuloTotal(_formatQuantidade(potencial))}',
                    style: TextStyle(
                      fontSize: 13,
                      color: potencial == null
                          ? Colors.orange.shade900
                          : Colors.grey[700],
                    ),
                  ),
                ),
              TextFormField(
                controller: _percentController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                autofocus: !widget.emEdicao,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() => _mensagemErro = null),
                validator: _validarPercentual,
                decoration: InputDecoration(
                  labelText: perdido
                      ? 'Percentual perdido *'
                      : 'Percentual fechado *',
                  hintText: 'Ex.: 25',
                  helperText:
                      '${perdido ? 'Quanto o concorrente levou' : 'Quanto você vendeu'}'
                      ' do potencial deste produtor. '
                      'Disponível: ${_formatQuantidade(disponivel)}%$jaLancado.',
                  helperMaxLines: 4,
                  suffixText: '%',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_digitaValor && !perdido) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _valorController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    final v = CategoriaGlobal.parseValorBr(value ?? '');
                    return v == null || v <= 0
                        ? 'Informe o valor vendido'
                        : null;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Valor vendido *',
                    prefixText: 'R\$ ',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              Builder(
                builder: (context) {
                  final pct = double.tryParse(
                    _percentController.text.replaceAll(',', '.'),
                  );
                  if (perdido ||
                      potencial == null ||
                      pct == null ||
                      pct < 0 ||
                      pct > 100) {
                    return const SizedBox.shrink();
                  }
                  String total(double v) =>
                      widget.categoria.rotuloTotal(_formatQuantidade(v));
                  final aberto = (100.0 - vendidoAntes - pct).clamp(0.0, 100.0);
                  return Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Text(
                      'Vendido neste lançamento: ${total(potencial * pct / 100)}\n'
                      'Ainda em aberto: ${total(potencial * aberto / 100)}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black87,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickData,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade400),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(fmt, style: const TextStyle(fontSize: 15)),
                      const Icon(Icons.calendar_today_outlined, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TipoFechamentoToggle(
                value: _tipoFechamento,
                onChanged: _onTipoFechamentoChanged,
                obrigatorio: true,
                erro: _erroTipoFechamento,
              ),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _tipoFechamento == TipoFechamento.perdido
                    ? Column(
                        key: const ValueKey('fechamento_fields'),
                        children: [
                          InkWell(
                            onTap: _pickDataFechamento,
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade400),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _dataFechamento == null
                                          ? 'Data do fechamento (opcional)'
                                          : DateFormat(
                                              'dd/MM/yyyy',
                                            ).format(_dataFechamento!),
                                      style: const TextStyle(fontSize: 15),
                                    ),
                                  ),
                                  if (_dataFechamento != null) ...[
                                    InkWell(
                                      onTap: () {
                                        setState(() => _dataFechamento = null);
                                      },
                                      child: const Padding(
                                        padding: EdgeInsets.all(4),
                                        child: Icon(Icons.close, size: 18),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  const Icon(
                                    Icons.calendar_today_outlined,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _nomeConcorrenteController,
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => _formKey.currentState?.validate(),
                            validator: (_) {
                              if (_tipoFechamento != TipoFechamento.perdido) {
                                return null;
                              }
                              final nome = _nomeConcorrenteController.text
                                  .trim();
                              if (nome.isEmpty) {
                                return 'Informe quem levou o negócio';
                              }
                              return null;
                            },
                            decoration: const InputDecoration(
                              labelText: 'Nome do concorrente *',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _motivoFechamentoController,
                            maxLines: 2,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Motivo (opcional)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      )
                    : const SizedBox.shrink(
                        key: ValueKey('no_concorrente_fields'),
                      ),
              ),
              TextField(
                controller: _observacaoController,
                maxLines: 2,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _salvar(),
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _salvando ? null : () => _fecharDialog(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _salvando ? null : _salvar,
          child: _salvando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.emEdicao ? 'Salvar' : 'Registrar'),
        ),
      ],
    );
  }

  Color _parseCor(String hex) {
    try {
      final h = hex.replaceAll('#', '');
      return Color(int.parse('FF$h', radix: 16));
    } catch (_) {
      return Colors.grey;
    }
  }

  String _formatQuantidade(double value) {
    return NumberFormat('#,##0.##', 'pt_BR').format(value);
  }
}
