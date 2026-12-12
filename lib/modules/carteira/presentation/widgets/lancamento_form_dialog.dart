import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import '../../../../core/session/local_session_identity.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/carteira_lancamento.dart';
import '../../domain/entities/categoria_global.dart';
import '../providers/carteira_providers.dart';
import 'carteira_keyboard_dismiss.dart';
import 'tipo_fechamento_toggle.dart';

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

    if (_userId.isEmpty) {
      setState(() => _mensagemErro = 'Entre na sua conta para continuar.');
      return;
    }

    final meta = await ref.read(
      metaCategoriaProvider(widget.categoria.id).future,
    );
    if (meta == null || meta.quantidade <= 0) {
      setState(
        () =>
            _mensagemErro = 'Configure a meta desta categoria antes de lançar.',
      );
      _rolarParaTopo();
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
      final quantidade = CarteiraLancamento.derivarQuantidade(
        metaQuantidade: meta.quantidade,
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
    final cor = _parseCor(widget.categoria.cor);
    final metaAsync = ref.watch(metaCategoriaProvider(widget.categoria.id));
    final meta = metaAsync.valueOrNull;
    final unidadeLabel = widget.categoria.unidadeLabel;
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
              if (metaAsync.isLoading)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              else if (meta == null || meta.quantidade <= 0)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Text(
                    'Defina a meta desta categoria na aba Categorias antes de registrar.',
                    style: TextStyle(
                      color: Colors.orange.shade900,
                      fontSize: 13,
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Meta total: ${widget.categoria.rotuloTotal(_formatQuantidade(meta.quantidade))}',
                    style: TextStyle(fontSize: 13, color: Colors.grey[700]),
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
                      'Disponível: ${_formatQuantidade(disponivel)}%.',
                  helperMaxLines: 4,
                  suffixText: '%',
                  border: const OutlineInputBorder(),
                ),
              ),
              Builder(
                builder: (context) {
                  final raw = double.tryParse(
                    _percentController.text.replaceAll(',', '.'),
                  );
                  final validPercent =
                      raw != null && raw >= 0.0 && raw <= 100.0;
                  if (!validPercent || meta == null || meta.quantidade <= 0) {
                    return const SizedBox.shrink();
                  }
                  final pct = raw.clamp(0.0, 100.0);
                  // Prévia de venda não se aplica ao que foi perdido.
                  if (perdido) return const SizedBox.shrink();
                  final realizado = CarteiraLancamento.derivarQuantidade(
                    metaQuantidade: meta.quantidade,
                    closedPercent: pct,
                  );
                  // Em aberto = o que ainda não foi vendido (perdido continua).
                  final vendidoAntes = CarteiraLancamento.somarPercentualVendido(
                    (lancados ?? const <CarteiraLancamento>[]).where(
                      (l) => l.id != widget.lancamentoExistente?.id,
                    ),
                  );
                  final residualPercent = (100.0 - vendidoAntes - pct).clamp(
                    0.0,
                    100.0,
                  );
                  final oportunidadeVolume =
                      CarteiraLancamento.derivarOportunidadeVolume(
                        metaQuantidade: meta.quantidade,
                        closedPercent: 100.0 - residualPercent,
                      );
                  final valorRef = widget.categoria.valorReferencia ?? 0.0;
                  final areaHa = widget.clientAreaHa;
                  final closedValuePerHa = valorRef * pct / 100;
                  final residualValuePerHa = valorRef * residualPercent / 100;
                  final totalOportunidade = residualValuePerHa * areaHa;
                  return Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Realizado: ${widget.categoria.rotuloTotal(_formatQuantidade(realizado))} '
                          '(${pct.toStringAsFixed(pct % 1 == 0 ? 0 : 1)}%)',
                          style: const TextStyle(fontSize: 13),
                        ),
                        Text(
                          'Em aberto: ${widget.categoria.rotuloTotal(_formatQuantidade(oportunidadeVolume))}',
                          style: const TextStyle(fontSize: 13),
                        ),
                        if (valorRef > 0 &&
                            widget.categoria.converteSacasHa) ...[
                          Text(
                            'Fechado: ${closedValuePerHa.toStringAsFixed(2)} $unidadeLabel',
                            style: const TextStyle(fontSize: 13),
                          ),
                          Text(
                            'Residual: ${residualValuePerHa.toStringAsFixed(2)} $unidadeLabel '
                            '(${residualPercent.toStringAsFixed(1)}%)',
                            style: const TextStyle(fontSize: 13),
                          ),
                          Text(
                            'Oportunidade total: R\$ ${totalOportunidade.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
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
          onPressed: _salvando || meta == null || meta.quantidade <= 0
              ? null
              : _salvar,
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
